import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_office/api/api_client.dart';
import 'package:smart_office/app/theme.dart';
import 'package:smart_office/models/user.dart';
import 'package:smart_office/modules/account/account_page.dart';
import 'package:smart_office/modules/account/pro_page.dart';
import 'package:smart_office/services/auth_service.dart';
import 'package:smart_office/services/billing_api.dart';
import 'package:smart_office/services/store_service.dart';
import 'package:smart_office/services/theme_controller.dart';

import 'screens_test.dart' show freePlan, loadFonts, shot;

class FakeStore implements ProStore {
  final purchasesCtrl = StreamController<List<StorePurchase>>.broadcast();
  final bought = <String>[];
  final finished = <String>[];
  String? lastToken;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<List<StoreProduct>> products(Set<String> ids) async => [
    StoreProduct('com.nestiy.smartoffice.pro.1month', 'Pro — 1 month', r'S$9.98'),
    StoreProduct('com.nestiy.smartoffice.pro.12months', 'Pro — 12 months', r'S$98.98'),
  ].where((p) => ids.contains(p.id)).toList();

  @override
  Stream<List<StorePurchase>> get purchases => purchasesCtrl.stream;

  @override
  Future<bool> buy(String productId, {required String accountToken}) async {
    bought.add(productId);
    lastToken = accountToken;
    return true;
  }

  @override
  Future<void> finish(StorePurchase p) async => finished.add(p.transactionId ?? '');

  void deliver(String productId, String tx) => purchasesCtrl.add([
    StorePurchase(productId: productId, status: StorePurchaseStatus.purchased, transactionId: tx, signedTransaction: 'jws-$tx'),
  ]);
}

class FakeBilling extends BillingApi {
  FakeBilling() : super(ApiClient());
  final calls = <String>[];

  /// What the next verify does: null = ok, or the exception to throw.
  ApiException? fail;

  @override
  Future<List<ProPlan>> plans() async => [
    ProPlan.fromJson({'id': 'pro-yearly', 'name': 'Pro — 12 months', 'months': 12, 'notes': null, 'designs': null, 'minutes': null, 'calendars': null, 'storageMb': 1024}),
    ProPlan.fromJson({'id': 'pro-monthly', 'name': 'Pro — 1 month', 'months': 1, 'notes': null, 'designs': null, 'minutes': null, 'calendars': null, 'storageMb': 1024}),
  ];

  @override
  Future<Map<String, dynamic>?> appleVerify({required String signedTransaction, required String productId, String? transactionId}) async {
    calls.add('$productId $transactionId $signedTransaction');
    final f = fail;
    if (f != null) throw f;
    return {'id': 'pro-yearly', 'name': 'Pro — 12 months', 'paid': true, 'expiresAt': DateTime(2027, 10, 22).millisecondsSinceEpoch, 'limits': {}};
  }
}

void main() {
  setUpAll(loadFonts);

  late FakeStore store;
  late FakeBilling billing;
  late AuthService auth;
  late StoreService service;

  setUp(() async {
    Get.reset();
    SharedPreferences.setMockInitialValues({});
    AppColors.dark = false;
    debugInAppPurchaseAvailable = true;
    await Get.put(ThemeController()).init();
    auth = Get.put(AuthService(ApiClient()));
    auth.user.value = AppUser(id: 42, email: 'ann@example.com', name: 'Ann', role: 'user', mustChangePassword: false, plan: freePlan(), country: 'SG');
    store = FakeStore();
    billing = Get.put<BillingApi>(FakeBilling()) as FakeBilling;
    service = Get.put(StoreService(store, billing, auth))..start();
  });

  tearDown(() => debugInAppPurchaseAvailable = null);

  test('the account token is a UUID the server can make too', () {
    final t = appAccountToken(42);
    expect(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$').hasMatch(t), isTrue);
    expect(t, appAccountToken(42));
    expect(t, isNot(appAccountToken(43)));
    // sha1("nestiy-user:42"), the same in PHP: sha1('nestiy-user:42')
    expect(t, '793a12c1-8c7f-0ae9-c730-5b90c8ec1d5e');
  });

  test('a purchase goes to the server, then it is finished and the plan updates', () async {
    await service.buy('com.nestiy.smartoffice.pro.12months');
    expect(store.bought, ['com.nestiy.smartoffice.pro.12months']);
    expect(store.lastToken, appAccountToken(42));
    store.deliver('com.nestiy.smartoffice.pro.12months', '2000000123');
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(billing.calls, ['com.nestiy.smartoffice.pro.12months 2000000123 jws-2000000123']);
    expect(store.finished, ['2000000123']);
    expect(auth.user.value!.plan.paid, isTrue);
  });

  test('if the server can’t take it yet, the purchase stays open and is tried again', () async {
    billing.fail = ApiException('Cannot reach the Nestiy server.', offline: true);
    store.deliver('com.nestiy.smartoffice.pro.1month', '77');
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(store.finished, isEmpty); // never dropped while unpaid on our side
    // an older website without the action is also kept
    billing.fail = ApiException('Unknown action.', status: 404, data: {'error': 'Unknown action.'});
    await service.retryWaiting();
    expect(store.finished, isEmpty);
    billing.fail = null;
    await service.retryWaiting();
    expect(store.finished, ['77']);
    expect(auth.user.value!.plan.paid, isTrue);
  });

  test('a purchase that belongs to another account is closed', () async {
    billing.fail = ApiException('This purchase was made with another Nestiy account.', status: 409, code: 'apple_other_account');
    store.deliver('com.nestiy.smartoffice.pro.1month', '88');
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(store.finished, ['88']);
    expect(auth.user.value!.plan.paid, isFalse);
  });

  test('a guest can’t buy; a purchase waits until someone signs in', () async {
    auth.user.value = AppUser(id: 0, email: '', name: '', role: 'user', mustChangePassword: false, plan: freePlan(), country: '', guest: true);
    await service.buy('com.nestiy.smartoffice.pro.1month');
    expect(store.bought, isEmpty);
    store.deliver('com.nestiy.smartoffice.pro.1month', '99');
    await Future<void>.delayed(Duration.zero);
    expect(billing.calls, isEmpty);
    auth.user.value = AppUser(id: 42, email: 'ann@example.com', name: 'Ann', role: 'user', mustChangePassword: false, plan: freePlan(), country: 'SG');
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(store.finished, ['99']);
  });

  testWidgets('Account → Go Pro → the Pro page with App Store prices', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GetMaterialApp(theme: buildTheme(), debugShowCheckedModeBanner: false, home: const AccountPage()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('go-pro')));
    await tester.pumpAndSettle();
    expect(find.byType(ProPage), findsOneWidget);
    expect(find.text('1 month of Pro'), findsOneWidget);
    expect(find.text('12 months of Pro'), findsOneWidget);
    expect(find.text(r'S$98.98'), findsOneWidget);
    await shot(tester, 'pro_page');
    await tester.scrollUntilVisible(find.text('Terms of use'), 200);
    expect(find.textContaining('does not renew automatically'), findsOneWidget);
    expect(find.text('Privacy policy'), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const ValueKey('buy-pro-yearly')), -200);
    await tester.tap(find.byKey(const ValueKey('buy-pro-yearly')));
    await tester.pump();
    expect(store.bought, ['com.nestiy.smartoffice.pro.12months']);
    await tester.runAsync(() async {
      store.deliver('com.nestiy.smartoffice.pro.12months', '5');
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(find.textContaining('Pro is on your account'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });
}
