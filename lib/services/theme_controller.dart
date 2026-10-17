import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/theme.dart';

/// Which theme to show: the phone's setting, or always light / dark.
enum ThemeChoice { system, light, dark }

/// The website's two themes (light fairy sky, dark twilight night). Follows the
/// phone unless the person picks one, which is remembered on this device.
class ThemeController extends GetxService with WidgetsBindingObserver {
  static const _key = 'nestiy-theme'; // same name as the website's setting

  final choice = ThemeChoice.system.obs;
  SharedPreferences? _prefs;

  bool get isDark => switch (choice.value) {
    ThemeChoice.dark => true,
    ThemeChoice.light => false,
    ThemeChoice.system => PlatformDispatcher.instance.platformBrightness == Brightness.dark,
  };

  /// Reads the saved choice; call before the app is built.
  Future<ThemeController> init() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      choice.value = ThemeChoice.values.firstWhere((c) => c.name == _prefs!.getString(_key), orElse: () => ThemeChoice.system);
    } catch (_) {
      // No storage: follow the phone.
    }
    AppColors.dark = isDark;
    WidgetsBinding.instance.addObserver(this);
    return this;
  }

  void set(ThemeChoice c) {
    choice.value = c;
    _prefs?.setString(_key, c.name);
    _apply();
  }

  /// The moon / sun button: switch to the other theme.
  void toggle() => set(isDark ? ThemeChoice.light : ThemeChoice.dark);

  void _apply() {
    if (AppColors.dark == isDark) return;
    AppColors.dark = isDark;
    Get.changeTheme(buildTheme());
    // Every screen (open ones under the top one too) reads its colours again.
    void rebuild(Element e) {
      e.markNeedsBuild();
      e.visitChildren(rebuild);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(rebuild);
  }

  @override
  void didChangePlatformBrightness() {
    if (choice.value == ThemeChoice.system) _apply();
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    super.onClose();
  }
}

/// Moon / sun button, like the website's header.
class ThemeButton extends StatelessWidget {
  const ThemeButton({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.find<ThemeController>();
    return Obx(() {
      c.choice.value;
      final dark = c.isDark;
      return IconButton(
        tooltip: dark ? 'Light theme' : 'Dark theme',
        icon: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
        onPressed: c.toggle,
      );
    });
  }
}
