import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import 'api/api_client.dart';
import 'app/theme.dart';
import 'modules/auth/login_page.dart';
import 'modules/home/home_shell.dart';
import 'services/auth_service.dart';
import 'services/billing_api.dart';
import 'services/calendar_api.dart';
import 'services/holiday_api.dart';
import 'services/minutes_api.dart';
import 'services/office_api.dart';
import 'services/store_service.dart';
import 'services/theme_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // A widget that fails to build shows a small notice instead of a grey screen.
  ErrorWidget.builder = (details) => const Material(
    color: Colors.transparent,
    child: Center(
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Text('Something went wrong showing this part.', textAlign: TextAlign.center),
      ),
    ),
  );
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);

  await Get.put(ThemeController(), permanent: true).init();

  final api = ApiClient();
  Get.put(api, permanent: true);
  Get.put(OfficeApi(api), permanent: true);
  Get.put(MinutesApi(api), permanent: true);
  Get.put(CalendarApi(api), permanent: true);
  Get.put(HolidayApi(), permanent: true);
  final auth = Get.put(AuthService(api), permanent: true);
  await auth.restore();
  final billing = Get.put(BillingApi(api), permanent: true);
  if (inAppPurchaseAvailable) {
    // listen from the start, so a purchase left unfinished last time is added to the account now
    Get.put(StoreService(AppStoreProStore(), billing, auth), permanent: true).start();
  }

  runApp(const SmartOfficeApp());
}

class SmartOfficeApp extends StatelessWidget {
  const SmartOfficeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(title: 'Smart Office', debugShowCheckedModeBanner: false, theme: buildTheme(), home: const AuthGate());
  }
}

/// Shows the sign-in screen or the person's Offices, and switches when they sign in or out.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = Get.find<AuthService>();
    return Obx(() {
      if (!auth.signedIn) {
        // Signed out (or the sign-in ended on another device): drop any open screens.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (Navigator.of(context).canPop()) Navigator.of(context).popUntil((r) => r.isFirst);
        });
        return const LoginPage();
      }
      final u = auth.user.value!;
      // A new page when a guest signs in, so it lists the account's Offices.
      return HomeShell(key: ValueKey(u.guest ? 'guest' : 'user-${u.id}'));
    });
  }
}
