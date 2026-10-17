import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get/get.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api/api_client.dart';
import '../office/office_doc.dart';
import '../widgets/country_picker.dart' show deviceCountry;
import '../widgets/dialogs.dart' show showMessage;
import 'office_api.dart';
import '../app/config.dart';
import '../models/user.dart';

/// The signed-in Smart Office account. Same accounts as the website: sign-in
/// goes through `api/auth.php`, which returns a token for the app.
class AuthService extends GetxService with WidgetsBindingObserver {
  AuthService(this.api);

  final ApiClient api;
  final _storage = const FlutterSecureStorage();
  static const _tokenKey = 'nestiy_app_token';

  final Rxn<AppUser> user = Rxn<AppUser>();

  /// Signed in, or using the app as a guest.
  bool get signedIn => user.value != null;
  bool get isGuest => user.value?.guest == true;

  /// The website was opened to buy a plan: refresh it when the app comes back.
  bool _awaitingWeb = false;

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    super.onClose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _awaitingWeb && signedIn && !isGuest) {
      _awaitingWeb = false;
      refresh().catchError((_) {});
    }
  }

  OfficeApi? get _offices => Get.isRegistered<OfficeApi>() ? Get.find<OfficeApi>() : null;

  /* ---------------- guest ---------------- */

  /// Uses the app without an account, with the free plan's limits from the website.
  /// Nothing is saved to the server, so the work is lost when the app closes.
  Future<void> continueAsGuest() async {
    var limits = <String, dynamic>{'notes': 2, 'designs': 2, 'minutes': 2, 'storageMb': 10};
    try {
      final res = await api.get('billing', 'plans');
      final free = res['free'];
      if (free is Map) limits = {...limits, ...free.cast<String, dynamic>()};
    } catch (_) {
      // Offline: the usual free limits.
    }
    final store = GuestStore(limits);
    _offices?.guest = store;
    user.value = AppUser(
      id: 0,
      email: '',
      name: '',
      role: 'user',
      mustChangePassword: false,
      plan: Plan.fromJson(store.planJson()),
      country: deviceCountry() ?? '',
      guest: true,
    );
  }

  /// Leaves guest mode (its Offices are dropped).
  void endGuest() {
    _offices?.guest = null;
    user.value = null;
  }

  /// After signing in from guest mode: put what was made as a guest into the account.
  Future<void> _keepGuestWork(GuestStore? store) async {
    final office = _offices;
    if (store == null || office == null) return;
    final list = store.offices.values.where((o) => officeItems(o).isNotEmpty).toList();
    if (list.isEmpty) return;
    var saved = 0;
    String? problem;
    for (final o in list) {
      try {
        final r = await office.save(o);
        updatePlan(r.plan);
        saved++;
      } on ApiException catch (e) {
        problem = e.message;
      }
    }
    showMessage(
      problem == null
          ? 'Your guest work is now saved in your account ($saved Office${saved == 1 ? '' : 's'}).'
          : 'Saved $saved of ${list.length} guest Offices. $problem',
      error: problem != null,
    );
  }

  /* ---------------- plans on the website ---------------- */

  /// Opens the website's plans already signed in (a one-time link); the plan is
  /// refreshed when the person comes back to the app.
  Future<void> openPlansOnWeb() async {
    final res = await api.post('auth', 'web_link', {'next': 'plans'});
    final url = res['url'] as String?;
    if (url == null) throw ApiException('The website did not return a link. Please update the website.');
    _awaitingWeb = true;
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  GoogleSignIn? _google;
  bool _checkingSession = false;

  /// Restores the saved sign-in, if the server still accepts it.
  Future<void> restore() async {
    api.onUnauthorized = _onUnauthorized;
    String? saved;
    try {
      saved = await _storage.read(key: _tokenKey);
    } catch (_) {
      saved = null;
    }
    if (saved == null) return;
    api.token = saved;
    try {
      final res = await api.get('auth', 'me');
      final u = res['user'];
      if (u is Map) {
        user.value = AppUser.fromJson(u.cast<String, dynamic>());
      } else {
        await _clear();
      }
    } on ApiException catch (e) {
      // Offline: keep the token and let the person retry from the sign-in screen.
      if (!e.offline) await _clear();
    }
  }

  /// Reloads the account (plan, usage) from the server.
  Future<void> refresh() async {
    if (isGuest) {
      final g = _offices?.guest;
      if (g != null) updatePlan(g.planJson());
      return;
    }
    final res = await api.get('auth', 'me');
    final u = res['user'];
    if (u is Map) {
      user.value = AppUser.fromJson(u.cast<String, dynamic>());
    } else {
      await _clear();
    }
  }

  /// Updates just the plan part of the account after a save or delete.
  void updatePlan(Map<String, dynamic>? planJson) {
    final u = user.value;
    if (u == null || planJson == null) return;
    user.value = u.copyWith(plan: Plan.fromJson(planJson));
  }

  Future<void> login(String email, String password) async {
    final res = await api.post('auth', 'login', {'email': email.trim().toLowerCase(), 'password': password});
    await _finish(res);
  }

  Future<void> register({required String name, required String email, required String password, required String country}) async {
    final res = await api.post('auth', 'register', {'email': email.trim().toLowerCase(), 'password': password, 'country': country});
    await _finish(res);
    if (name.trim().isNotEmpty) {
      try {
        await updateName(name.trim());
      } catch (_) {
        // The account exists; the name can be set later in Account.
      }
    }
  }

  /// Returns false if the person closed the Google sheet.
  Future<bool> signInWithGoogle() async {
    final google = await _googleClient();
    await google.signOut().catchError((_) => null); // always show the account picker
    final account = await google.signIn();
    if (account == null) return false;
    final auth = await account.authentication;
    final idToken = auth.idToken;
    if (idToken == null) {
      throw ApiException('Google did not return a sign-in token. Please try again.');
    }
    final res = await api.post('auth', 'google', {'credential': idToken});
    await _finish(res);
    return true;
  }

  // The token Google gives the app must be addressed to the website's client ID,
  // because that is what auth.php checks. The website tells us which one it uses.
  Future<GoogleSignIn> _googleClient() async {
    if (_google != null) return _google!;
    final cfg = await api.get('auth', 'config');
    final clientId = (cfg['googleClientId'] as String?) ?? '';
    if (clientId.isEmpty) throw ApiException('Google sign-in is not set up on the Nestiy website yet.');
    _google = GoogleSignIn(
      scopes: const ['email', 'profile'],
      clientId: Platform.isIOS ? AppConfig.googleIosClientId : null,
      serverClientId: clientId,
    );
    return _google!;
  }

  /// Returns false if the person closed the Apple sheet.
  Future<bool> signInWithApple() async {
    final rawNonce = _nonce();
    AuthorizationCredentialAppleID cred;
    try {
      cred = await SignInWithApple.getAppleIDCredential(
        scopes: const [AppleIDAuthorizationScopes.email, AppleIDAuthorizationScopes.fullName],
        nonce: sha256.convert(utf8.encode(rawNonce)).toString(),
      );
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) return false;
      rethrow;
    }
    final token = cred.identityToken;
    if (token == null) throw ApiException('Apple did not return a sign-in token. Please try again.');
    // Apple shares the name only the first time someone signs in to the app.
    final name = [cred.givenName, cred.familyName].whereType<String>().join(' ').trim();
    final res = await api.post('auth', 'apple', {'identityToken': token, 'name': name, 'nonce': rawNonce});
    await _finish(res);
    return true;
  }

  Future<void> updateCountry(String country) async {
    final res = await api.post('auth', 'update_country', {'country': country});
    _setUser(res);
  }

  Future<void> updateName(String name) async {
    final res = await api.post('auth', 'update_name', {'name': name});
    _setUser(res);
  }

  Future<void> changePassword(String current, String next) async {
    final res = await api.post('auth', 'change_password', {'current': current, 'next': next});
    // Changing the password signs out every device; the server sends this one a new token.
    final t = res['token'] as String?;
    if (t != null) await _saveToken(t);
    _setUser(res);
  }

  Future<void> logout() async {
    try {
      await api.post('auth', 'logout');
    } catch (_) {
      // Signing out locally is what matters.
    }
    await _google?.signOut().catchError((_) => null);
    await _clear();
  }

  /// Permanently deletes the account and everything saved in it (website too).
  Future<void> deleteAccount({String? password}) async {
    await api.post('auth', 'delete_account', {'confirm': 'DELETE', if (password != null && password.isNotEmpty) 'password': password});
    await _google?.signOut().catchError((_) => null);
    await _clear();
  }

  Future<void> _finish(Map<String, dynamic> res) async {
    final t = res['token'] as String?;
    if (t == null) throw ApiException('Sign-in failed: the server did not return a token. Please update the website.');
    final guestStore = _offices?.guest;
    _offices?.guest = null;
    await _saveToken(t);
    _setUser(res);
    await _keepGuestWork(guestStore);
  }

  void _setUser(Map<String, dynamic> res) {
    final u = res['user'];
    if (u is Map) user.value = AppUser.fromJson(u.cast<String, dynamic>());
  }

  Future<void> _saveToken(String t) async {
    api.token = t;
    try {
      await _storage.write(key: _tokenKey, value: t);
    } catch (_) {
      // Keychain unavailable: stay signed in for this run only.
    }
  }

  Future<void> _clear() async {
    api.token = null;
    _offices?.guest = null;
    user.value = null;
    try {
      await _storage.delete(key: _tokenKey);
    } catch (_) {}
  }

  // A 401 can also mean "wrong current password", so ask the server whether the
  // sign-in itself has ended before signing out.
  Future<void> _onUnauthorized() async {
    if (_checkingSession || api.token == null) return;
    _checkingSession = true;
    try {
      final res = await api.get('auth', 'me');
      if (res['user'] == null) await _clear();
    } catch (_) {
      // Leave things as they are; the next request will tell.
    } finally {
      _checkingSession = false;
    }
  }

  String _nonce([int length = 32]) {
    const chars = '0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._';
    final r = Random.secure();
    return List.generate(length, (_) => chars[r.nextInt(chars.length)]).join();
  }
}
