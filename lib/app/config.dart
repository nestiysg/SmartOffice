import 'dart:io' show Platform;

/// App-wide settings. The app talks to the same PHP API (and so the same
/// accounts, Offices and plan limits) as the Smart Office website.
class AppConfig {
  AppConfig._();

  /// Website the API lives on. Override for testing with
  /// `--dart-define=NESTIY_SITE=http://10.0.2.2:8099`.
  static const String siteUrl = String.fromEnvironment('NESTIY_SITE', defaultValue: 'https://www.nestiy.com');

  static String get apiBase => '$siteUrl/api';

  /// Smart Office on the website, where plans are bought and managed.
  static String get webOfficeUrl => '$siteUrl/workplace.html';

  static const String privacyUrl = 'https://www.nestiy.com/privacy-policy.html';
  static const String supportEmail = 'hello@nestiy.com';

  /// Whether the app may point people to the website to buy or upgrade a plan.
  ///
  /// On (the owner's choice): "Go Pro" opens the website's plans, signed in.
  /// Store rules differ by region: the App Store allows a link to buy on the web
  /// in the US storefront; elsewhere Apple and Google may ask for their own
  /// in-app purchase or link programmes. Build with
  /// `--dart-define=WEB_UPGRADE_LINK=false` to hide the button for a store
  /// review if needed; plans bought on the website still work in the app.
  static const bool showWebUpgradeLink = bool.fromEnvironment('WEB_UPGRADE_LINK', defaultValue: true);

  /// The iOS OAuth client ID from Google Cloud (same project as the website's
  /// Google client ID). It must match `GIDClientID` and the URL scheme in
  /// ios/Runner/Info.plist. Until it is set, the Google button is hidden on iOS,
  /// because Google answers a placeholder ID with "400. That's an error".
  static const String googleIosClientId = '599386397163-kppp3ba14jmk9f90olf4v2pridsd6o2p.apps.googleusercontent.com';

  static bool get googleSignInAvailable => !Platform.isIOS || googleIosClientId.isNotEmpty;

  /// Sign in with Apple is offered on iPhone / iPad only.
  static bool get appleSignInAvailable => Platform.isIOS;

  /// Sent as `X-Nestiy-Device` so people can tell their signed-in devices apart.
  static String get deviceLabel => Platform.isIOS ? 'Smart Office for iPhone' : 'Smart Office for Android';
}
