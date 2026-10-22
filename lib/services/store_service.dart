import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:crypto/crypto.dart';
import 'package:get/get.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../api/api_client.dart';
import 'auth_service.dart';
import 'billing_api.dart';

/// The App Store products for the website's Pro plans (plan id → product id).
/// They are non-renewing subscriptions, like the plans on the website: each buys
/// a fixed time of Pro and never renews by itself.
const kAppleProducts = {'pro-monthly': 'com.nestiy.smartoffice.pro.1month', 'pro-yearly': 'com.nestiy.smartoffice.pro.12months'};

/// Server answers (`code`) that mean a transaction can never be added, so it is finished.
const kFinalAppleRefusals = {'apple_other_account', 'apple_invalid'};

/// Pro can be bought in the app on iPhone and iPad (App Store In-App Purchase).
bool get inAppPurchaseAvailable => debugInAppPurchaseAvailable ?? Platform.isIOS;

/// Tests set this to show the purchase screens off iOS.
bool? debugInAppPurchaseAvailable;

/// The `appAccountToken` for an account: the server makes the same one, so a
/// purchase can only be added to the account that made it.
String appAccountToken(int userId) {
  final h = sha1.convert(utf8.encode('nestiy-user:$userId')).toString();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20, 32)}';
}

/// A product as the store shows it (the price is in the person's own currency).
class StoreProduct {
  StoreProduct(this.id, this.title, this.price);
  final String id, title, price;
}

enum StorePurchaseStatus { pending, purchased, canceled, error }

class StorePurchase {
  StorePurchase({required this.productId, required this.status, this.transactionId, this.signedTransaction = '', this.error, this.raw});
  final String productId;
  final StorePurchaseStatus status;
  final String? transactionId;

  /// The App Store's signed transaction (JWS) for the server to check.
  final String signedTransaction;
  final String? error;

  /// The plugin's object, needed to finish the transaction.
  final Object? raw;
}

/// The store itself (StoreKit through in_app_purchase); replaced in tests.
abstract class ProStore {
  Future<bool> isAvailable();
  Future<List<StoreProduct>> products(Set<String> ids);
  Stream<List<StorePurchase>> get purchases;
  Future<bool> buy(String productId, {required String accountToken});

  /// Tells the store the purchase is done (after the server added it to the account).
  Future<void> finish(StorePurchase p);
}

class AppStoreProStore implements ProStore {
  final _iap = InAppPurchase.instance;
  final _products = <String, ProductDetails>{};

  @override
  Future<bool> isAvailable() => _iap.isAvailable();

  @override
  Future<List<StoreProduct>> products(Set<String> ids) async {
    final res = await _iap.queryProductDetails(ids);
    for (final p in res.productDetails) {
      _products[p.id] = p;
    }
    return [for (final p in res.productDetails) StoreProduct(p.id, p.title, p.price)];
  }

  @override
  Stream<List<StorePurchase>> get purchases => _iap.purchaseStream.map(
    (list) => [
      for (final p in list)
        StorePurchase(
          productId: p.productID,
          status: switch (p.status) {
            PurchaseStatus.pending => StorePurchaseStatus.pending,
            PurchaseStatus.purchased || PurchaseStatus.restored => StorePurchaseStatus.purchased,
            PurchaseStatus.canceled => StorePurchaseStatus.canceled,
            PurchaseStatus.error => StorePurchaseStatus.error,
          },
          transactionId: p.purchaseID,
          signedTransaction: p.verificationData.serverVerificationData,
          error: p.error?.message,
          raw: p,
        ),
    ],
  );

  @override
  Future<bool> buy(String productId, {required String accountToken}) async {
    final p = _products[productId] ?? (await _iap.queryProductDetails({productId})).productDetails.firstOrNull;
    if (p == null) return false;
    // non-renewing subscriptions can be bought again, so they go through the consumable path
    return _iap.buyConsumable(purchaseParam: PurchaseParam(productDetails: p, applicationUserName: accountToken));
  }

  @override
  Future<void> finish(StorePurchase p) async {
    final raw = p.raw;
    if (raw is PurchaseDetails && raw.pendingCompletePurchase) await _iap.completePurchase(raw);
  }
}

/// Buying Pro in the app. Every purchase goes to the server, which checks it with
/// Apple and adds the plan to the account (the same plan as on the website); only
/// then is it finished. One the server couldn't take yet (no connection, signed
/// out) stays unfinished, and the store hands it over again on the next start.
class StoreService extends GetxService {
  StoreService(this.store, this.billing, this.auth);
  final ProStore store;
  final BillingApi billing;
  final AuthService auth;

  /// A purchase is in progress (waiting for the store or the server).
  final busy = false.obs;

  /// Purchases that went through: the plan is on the account.
  final completed = StreamController<String>.broadcast();

  /// Problems to show.
  final problems = StreamController<String>.broadcast();

  StreamSubscription<List<StorePurchase>>? _sub;
  final _waiting = <String, StorePurchase>{};

  void start() {
    _sub ??= store.purchases.listen(_handle, onError: (Object e) => problems.add('The App Store reported a problem: $e'));
    // after signing in, hand over purchases that were waiting for an account
    ever(auth.user, (_) => retryWaiting());
  }

  @override
  void onClose() {
    _sub?.cancel();
    super.onClose();
  }

  bool get canBuy => auth.signedIn && !auth.isGuest;

  Future<void> buy(String productId) async {
    final u = auth.user.value;
    if (u == null || u.guest) {
      problems.add('Sign in or create a free account first, so Pro is kept on your account.');
      return;
    }
    busy.value = true;
    try {
      final ok = await store.buy(productId, accountToken: appAccountToken(u.id));
      if (!ok) {
        busy.value = false;
        problems.add('The App Store could not start the purchase. Please try again.');
      }
    } catch (e) {
      busy.value = false;
      problems.add('The App Store could not start the purchase: $e');
    }
  }

  Future<void> retryWaiting() async {
    if (!canBuy) return;
    for (final p in _waiting.values.toList()) {
      await _deliver(p);
    }
  }

  Future<void> _handle(List<StorePurchase> list) async {
    for (final p in list) {
      switch (p.status) {
        case StorePurchaseStatus.pending:
          busy.value = true;
        case StorePurchaseStatus.canceled:
          busy.value = false;
          await store.finish(p);
        case StorePurchaseStatus.error:
          busy.value = false;
          await store.finish(p);
          problems.add(p.error ?? 'The purchase did not go through.');
        case StorePurchaseStatus.purchased:
          await _deliver(p);
      }
    }
  }

  final _inFlight = <String>{};

  Future<void> _deliver(StorePurchase p) async {
    final key = p.transactionId ?? p.signedTransaction;
    if (!canBuy) {
      _waiting[key] = p; // added once someone signs in
      busy.value = false;
      return;
    }
    if (!_inFlight.add(key)) return; // already on its way to the server
    _waiting.remove(key);
    busy.value = true;
    try {
      final plan = await billing.appleVerify(signedTransaction: p.signedTransaction, productId: p.productId, transactionId: p.transactionId);
      await store.finish(p);
      auth.updatePlan(plan);
      completed.add(p.productId);
    } on ApiException catch (e) {
      if (kFinalAppleRefusals.contains(e.code)) {
        // the server refused it for good (e.g. it was added to another account): don't keep it open
        await store.finish(p);
        problems.add(e.message);
      } else {
        // anything else (no connection, server trouble, an older website): keep it and try again later,
        // so a paid purchase is never dropped
        _waiting[key] = p;
        problems.add(
          'Your purchase went through, but Nestiy could not add it to your account yet (${e.message}). '
          'It will be added automatically next time; you will not be charged again.',
        );
      }
    } finally {
      _inFlight.remove(key);
      busy.value = false;
    }
  }
}
