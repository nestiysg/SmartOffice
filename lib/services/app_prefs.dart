import 'package:shared_preferences/shared_preferences.dart';

/// Small things the app remembers on this phone between launches (not on the account):
/// the tab that was open and the calendar picked on the Calendar tab.
class AppPrefs {
  AppPrefs._();

  static const lastTabKey = 'smartoffice-last-tab';
  static const calendarKey = 'smartoffice-calendar';

  static SharedPreferences? _prefs;

  /// Call once before the app is built. Without storage nothing is remembered.
  static Future<void> init() async {
    try {
      _prefs = await SharedPreferences.getInstance();
    } catch (_) {
      _prefs = null;
    }
  }

  static String? get(String key) => _prefs?.getString(key);

  static void set(String key, String? value) {
    final p = _prefs;
    if (p == null) return;
    if (value == null || value.isEmpty) {
      p.remove(key);
    } else {
      p.setString(key, value);
    }
  }
}
