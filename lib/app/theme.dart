import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Nestiy colours: a clean, bright light theme (white cards on soft grey, coral
/// accents) and the twilight night in the dark theme. Accents come from the official
/// character (brand/nestiy-turnaround.jpg): the coral roof, the blue chimney, the
/// iridescent wings and the peach glow.
///
/// The colours follow [dark], which [ThemeController] sets before the app rebuilds.
class AppColors {
  AppColors._();

  /// Whether the dark (twilight) theme is showing.
  static bool dark = false;

  static Color _p(int light, int night) => Color(dark ? night : light);

  // Page background, top to bottom.
  static Color get skyTop => _p(0xFFFFFFFF, 0xFF1B2257);
  static Color get skyMid => _p(0xFFF8F8FB, 0xFF111539);
  static Color get skyBottom => _p(0xFFF4F4F8, 0xFF0E1230);

  /// Coral roof by day, peach glow at night: buttons and highlights.
  static Color get primary => _p(0xFFE9776C, 0xFFFFCB8E);

  /// Accent text and icons.
  static Color get primaryDeep => _p(0xFFD86C64, 0xFFF29E94);

  /// Text and icons on [primary].
  static Color get onPrimary => _p(0xFFFFFFFF, 0xFF2A1734);

  /// Chimney blue and wing lavender / pink: accents.
  static Color get blue => _p(0xFF4C9DBF, 0xFF6CC4D8);
  static Color get lavender => _p(0xFFB7A8EE, 0xFFC8BDF2);
  static Color get pink => _p(0xFFF2C3DF, 0xFFF2C9E4);
  static Color get peach => _p(0xFFFDE3C8, 0xFFFFD9A8);

  /// Soft fill for chips, progress tracks and selected states.
  static Color get soft => _p(0xFFECEDF3, 0xFF2B3270);

  static Color get deep => _p(0xFF222634, 0xFFF3F1FA); // headings
  static Color get ink => _p(0xFF2B2F45, 0xFFECE9F7); // body text
  static Color get muted => _p(0xFF6E7391, 0xFFA3A6C8);
  static Color get success => _p(0xFF55B68A, 0xFF7EE0B5);
  static Color get amber => _p(0xFFF0AE57, 0xFFF2B84B);
  static Color get danger => _p(0xFFE0665E, 0xFFFF6B5E);
  static Color get surface => skyMid;
  static Color get line => _p(0xFFE7E8F0, 0xFF2C3266);

  /// Cards and their rim.
  static Color get card => _p(0xFFFFFFFF, 0xFF1B2150);
  static Color get cardRim => _p(0x00FFFFFF, 0x1FC8BDF2);

  /// Sheets, dialogs, menus and bars that sit on top.
  static Color get sheet => _p(0xFFFFFFFF, 0xFF181D45);

  /// The tab bar.
  static Color get bar => _p(0xFFFFFFFF, 0xFF141940);

  /// Floating dark pill buttons ("+ New").
  static Color get pill => _p(0xFF222634, 0xFFFFCB8E);
  static Color get onPill => _p(0xFFFFFFFF, 0xFF2A1734);

  /// Text field background.
  static Color get field => _p(0xFFFFFFFF, 0xFF1D2250);

  /// Soft shadow under cards and bars.
  static Color get shadow => _p(0xFF282C5A, 0xFF000000);

  /// Light veil behind dialogs.
  static Color get barrier => _p(0x66222634, 0x99040618);

  /// Warning and notice cards.
  static Color get notice => _p(0xFFFFF4E4, 0xFF3A2E3A);
  static Color get errorFill => _p(0xFFFDECEA, 0xFF40243A);
}

const kHeadingFont = 'Nunito';

/// Veil behind dialogs (lavender by day, deep night in the dark theme).
Color get kDialogBarrier => AppColors.barrier;

TextStyle heading(double size, {Color? color, FontWeight weight = FontWeight.w800}) =>
    TextStyle(fontFamily: kHeadingFont, fontSize: size, fontWeight: weight, color: color ?? AppColors.deep, height: 1.15);

/// The theme for the current [AppColors.dark].
ThemeData buildTheme() {
  final dark = AppColors.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.primary,
    brightness: dark ? Brightness.dark : Brightness.light,
    primary: AppColors.primary,
    onPrimary: AppColors.onPrimary,
    secondary: AppColors.blue,
    surface: AppColors.sheet,
    onSurface: AppColors.ink,
    error: AppColors.danger,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: 'Inter');
  final round20 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(20));
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.skyMid,
    textTheme: base.textTheme.apply(bodyColor: AppColors.ink, displayColor: AppColors.deep),
    iconTheme: IconThemeData(color: AppColors.deep),
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.skyTop,
      foregroundColor: AppColors.deep,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: heading(21),
      systemOverlayStyle: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
    ),
    cardTheme: CardThemeData(
      color: AppColors.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: AppColors.cardRim, width: 1),
      ),
    ),
    listTileTheme: ListTileThemeData(iconColor: AppColors.deep, textColor: AppColors.ink),
    dividerTheme: DividerThemeData(color: AppColors.line, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.field,
      labelStyle: TextStyle(color: AppColors.muted),
      hintStyle: TextStyle(color: AppColors.muted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: AppColors.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: AppColors.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: AppColors.lavender, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.onPrimary,
        minimumSize: const Size.fromHeight(54),
        shape: const StadiumBorder(),
        textStyle: heading(17, color: AppColors.onPrimary),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: AppColors.field,
        minimumSize: const Size.fromHeight(54),
        foregroundColor: AppColors.deep,
        side: BorderSide(color: AppColors.line),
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
      backgroundColor: AppColors.pill,
      foregroundColor: AppColors.onPill,
      elevation: 6,
      extendedTextStyle: TextStyle(fontFamily: 'Inter', fontSize: 15.5, fontWeight: FontWeight.w600, color: AppColors.onPill),
      shape: const StadiumBorder(),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.sheet,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      titleTextStyle: heading(20),
      contentTextStyle: TextStyle(fontFamily: 'Inter', fontSize: 15, height: 1.45, color: AppColors.ink),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: AppColors.sheet,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: AppColors.sheet,
      shape: round20,
      surfaceTintColor: Colors.transparent,
      textStyle: TextStyle(fontFamily: 'Inter', fontSize: 15, color: AppColors.ink),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.field,
      selectedColor: AppColors.soft,
      side: BorderSide(color: AppColors.line),
      labelStyle: TextStyle(fontFamily: 'Inter', color: AppColors.ink),
      checkmarkColor: AppColors.primaryDeep,
    ),
    snackBarTheme: SnackBarThemeData(shape: round20, behavior: SnackBarBehavior.floating),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: AppColors.primary),
  );
}
