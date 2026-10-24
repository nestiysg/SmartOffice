// The review screenshot for the two In-App Purchase products (App Store Connect →
// In-App Purchases → product → Review Information): the Pro page as people see it.
//
//   flutter test test/iap_review_screenshot_test.dart --update-goldens \
//     --dart-define=STORE_SHOTS=store/raw
//
// Writes store/raw/iap/pro-page-{1320x2868,1290x2796}.png (skipped without STORE_SHOTS); the
// uploaded copies (flattened to RGB, no transparency) are in store/appstore/iap-review/.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_office/api/api_client.dart';
import 'package:smart_office/app/theme.dart';
import 'package:smart_office/models/user.dart';
import 'package:smart_office/modules/account/pro_page.dart';
import 'package:smart_office/services/auth_service.dart';
import 'package:smart_office/services/billing_api.dart';
import 'package:smart_office/services/store_service.dart';
import 'package:smart_office/services/theme_controller.dart';

import 'screens_test.dart' show freePlan, loadFonts;
import 'store_test.dart' show FakeBilling, FakeStore;

const _out = String.fromEnvironment('STORE_SHOTS');

void main() {
  setUpAll(loadFonts);

  // iPhone 6.9" and 6.7" (App Store Connect takes either)
  for (final (size, dpr) in const [(Size(440, 956), 3.0), (Size(430, 932), 3.0)]) {
    final px = '${(size.width * dpr).round()}x${(size.height * dpr).round()}';
    testWidgets('IAP review screenshot $px', skip: _out.isEmpty, (tester) async {
      Get.reset();
      SharedPreferences.setMockInitialValues({});
      AppColors.dark = false;
      debugInAppPurchaseAvailable = true;
      addTearDown(() => debugInAppPurchaseAvailable = null);
      await Get.put(ThemeController()).init();
      final auth = Get.put(AuthService(ApiClient()));
      auth.user.value = AppUser(id: 1, email: 'ann@example.com', name: 'Ann Lee', role: 'user', mustChangePassword: false, plan: freePlan(), country: 'SG');
      final billing = Get.put<BillingApi>(FakeBilling()) as FakeBilling;
      Get.put(StoreService(FakeStore(), billing, auth)).start();

      tester.view.physicalSize = size * dpr;
      tester.view.devicePixelRatio = dpr;
      tester.view.padding = FakeViewPadding(top: 62 * dpr, bottom: 34 * dpr);
      tester.view.viewPadding = FakeViewPadding(top: 62 * dpr, bottom: 34 * dpr);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(GetMaterialApp(theme: buildTheme(), debugShowCheckedModeBanner: false, home: const ProPage()));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        for (final e in tester.allElements.where((e) => e.widget is Image).toList()) {
          await precacheImage((e.widget as Image).image, e);
        }
      });
      await tester.pumpAndSettle();
      await expectLater(find.byType(GetMaterialApp), matchesGoldenFile('$_out/iap/pro-page-$px.png'));
    });
  }
}
