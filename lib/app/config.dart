import 'dart:io' show Platform;

/// App-wide settings. The app talks to the same PHP API (and so the same
/// accounts and Offices) as the My Office website.
class AppConfig {
  AppConfig._();

  /// Website the API lives on. Override for testing with
  /// `--dart-define=NESTIY_SITE=http://10.0.2.2:8099`.
  /// The AI service the website uses (Admin > AI engine), named when the app asks permission to
  /// send something to it (App Store guideline 5.1.2(i)). Change it if the website's engine changes.
  static const aiProvider = 'Google (Gemini)';

  static const String siteUrl = String.fromEnvironment('NESTIY_SITE', defaultValue: 'https://www.nestiy.com');

  static String get apiBase => '$siteUrl/api';

  static const String privacyUrl = 'https://www.nestiy.com/privacy-policy.html';
  static const String termsUrl = 'https://www.nestiy.com/terms.html';
  static const String supportEmail = 'hello@nestiy.com';

  /// The iOS OAuth client ID from Google Cloud (same project as the website's
  /// Google client ID). It must match `GIDClientID` and the URL scheme in
  /// ios/Runner/Info.plist. Until it is set, the Google button is hidden on iOS,
  /// because Google answers a placeholder ID with "400. That's an error".
  static const String googleIosClientId = '599386397163-kppp3ba14jmk9f90olf4v2pridsd6o2p.apps.googleusercontent.com';

  static bool get googleSignInAvailable => !Platform.isIOS || googleIosClientId.isNotEmpty;

  /// Sign in with Apple is offered on iPhone / iPad only.
  static bool get appleSignInAvailable => Platform.isIOS;

  /// Sent as `X-Nestiy-Device` so people can tell their signed-in devices apart.
  static String get deviceLabel => Platform.isIOS ? 'My Office for iPhone' : 'My Office for Android';
}
