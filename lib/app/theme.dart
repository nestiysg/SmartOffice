import 'package:flutter/material.dart';

/// Nestiy "fairy sky" colours, taken from the official character (brand/nestiy-turnaround.jpg):
/// a soft blue sky, the coral roof, the blue chimney, the iridescent wings and the peach glow.
class AppColors {
  AppColors._();

  // Sky background, top to bottom.
  static const skyTop = Color(0xFFD7E9F8);
  static const skyMid = Color(0xFFEAF2FB);
  static const skyBottom = Color(0xFFF7EEF6);

  /// Coral roof: buttons, highlights.
  static const primary = Color(0xFFEA7F74);
  static const primaryDeep = Color(0xFFD86C64);

  /// Chimney blue and wing lavender / pink: accents.
  static const blue = Color(0xFF4C9DBF);
  static const lavender = Color(0xFFB7A8EE);
  static const pink = Color(0xFFF2C3DF);
  static const peach = Color(0xFFFDE3C8);

  /// Soft fill for chips, progress tracks and selected states.
  static const soft = Color(0xFFEEF0FB);

  static const deep = Color(0xFF2F3A68); // headings
  static const ink = Color(0xFF3A3F5E); // body text
  static const muted = Color(0xFF7F86A8);
  static const success = Color(0xFF55B68A);
  static const amber = Color(0xFFF0AE57);
  static const danger = Color(0xFFE0665E);
  static const surface = skyMid;
  static const line = Color(0xFFE3E6F5);
}

const kHeadingFont = 'Nunito';

/// Light lavender veil behind dialogs (instead of the default dark grey).
const kDialogBarrier = Color(0x663E4580);

TextStyle heading(double size, {Color color = AppColors.deep, FontWeight weight = FontWeight.w800}) =>
    TextStyle(fontFamily: kHeadingFont, fontSize: size, fontWeight: weight, color: color, height: 1.15);

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.primary,
    primary: AppColors.primary,
    secondary: AppColors.blue,
    surface: Colors.white,
    onSurface: AppColors.ink,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: 'Inter');
  final round20 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(20));
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.skyMid,
    textTheme: base.textTheme.apply(bodyColor: AppColors.ink, displayColor: AppColors.deep),
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.skyTop,
      foregroundColor: AppColors.deep,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: heading(21),
    ),
    cardTheme: CardThemeData(
      color: Colors.white.withValues(alpha: 0.9),
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.95), width: 1.2),
      ),
    ),
    listTileTheme: const ListTileThemeData(iconColor: AppColors.deep, textColor: AppColors.ink),
    dividerTheme: const DividerThemeData(color: AppColors.line, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      labelStyle: const TextStyle(color: AppColors.muted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.lavender, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(54),
        shape: const StadiumBorder(),
        textStyle: heading(17, color: Colors.white),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: Colors.white,
        minimumSize: const Size.fromHeight(54),
        foregroundColor: AppColors.deep,
        side: const BorderSide(color: AppColors.line),
        shape: const StadiumBorder(),
        textStyle: heading(16, weight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.primaryDeep,
        textStyle: const TextStyle(fontFamily: 'Inter', fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      elevation: 3,
      extendedTextStyle: heading(16, color: Colors.white),
      shape: const StadiumBorder(),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      titleTextStyle: heading(20),
      contentTextStyle: const TextStyle(fontFamily: 'Inter', fontSize: 15, height: 1.45, color: AppColors.ink),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    popupMenuTheme: PopupMenuThemeData(color: Colors.white, shape: round20, surfaceTintColor: Colors.transparent),
    snackBarTheme: SnackBarThemeData(shape: round20, behavior: SnackBarBehavior.floating),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.primary),
  );
}
