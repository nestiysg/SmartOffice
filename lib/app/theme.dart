import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The My Wallet look (owner's choice, Nov 2026), shared by the Nestiy apps: clean white cards
/// on a near-white page, Nestiy green for actions and highlights, and warm green-tinted greys in
/// the dark theme. The character is Green (brand/green).
///
/// The colours follow [dark], which [ThemeController] sets before the app rebuilds.
class AppColors {
  AppColors._();

  /// Whether the dark theme is showing.
  static bool dark = false;

  static Color _p(int light, int night) => Color(dark ? night : light);

  // Page background (flat, as in My Wallet).
  static Color get skyTop => _p(0xFFFAFAFA, 0xFF121614);
  static Color get skyMid => _p(0xFFFAFAFA, 0xFF121614);
  static Color get skyBottom => _p(0xFFFAFAFA, 0xFF121614);

  /// Nestiy green: buttons and highlights.
  static Color get primary => _p(0xFF2E7D32, 0xFF4CAF50);

  /// Accent text and icons.
  static Color get primaryDeep => _p(0xFF2E7D32, 0xFF7CC383);

  /// Text and icons on [primary].
  static Color get onPrimary => const Color(0xFFFFFFFF);

  /// Accents: teal, soft green, warm pink and peach tints.
  static Color get blue => _p(0xFF0D9488, 0xFF2DD4BF);
  static Color get lavender => _p(0xFF70B275, 0xFF7CC383);
  static Color get pink => _p(0xFFFCE7F3, 0xFF3A2430);
  static Color get peach => _p(0xFFFFF7ED, 0xFF2A2119);

  /// Soft fill for chips, progress tracks and selected states.
  static Color get soft => _p(0xFFE8F5E9, 0xFF1C3324);

  static Color get deep => _p(0xFF212121, 0xFFECEFEC); // headings
  static Color get ink => _p(0xFF212121, 0xFFECEFEC); // body text
  static Color get muted => _p(0xFF64748B, 0xFFA7B2AA);
  static Color get success => _p(0xFF15803D, 0xFF4ADE80);
  static Color get amber => _p(0xFFD97706, 0xFFFBBF24);
  static Color get danger => _p(0xFFEF233C, 0xFFF87171);
  static Color get surface => skyMid;
  static Color get line => _p(0xFFE5E7EB, 0xFF323A35);

  /// Cards and their border.
  static Color get card => _p(0xFFFFFFFF, 0xFF1C211E);
  static Color get cardRim => _p(0xFFE5E7EB, 0xFF323A35);

  /// Sheets, dialogs, menus and bars that sit on top.
  static Color get sheet => _p(0xFFFFFFFF, 0xFF1C211E);

  /// The tab bar.
  static Color get bar => _p(0xFFFFFFFF, 0xFF1C211E);

  /// Floating buttons ("+ New"): Nestiy green, as in My Wallet.
  static Color get pill => _p(0xFF2E7D32, 0xFF4CAF50);
  static Color get onPill => const Color(0xFFFFFFFF);

  /// Text field background.
  static Color get field => _p(0xFFF5F5F5, 0xFF242B27);

  /// Soft shadow under cards and bars.
  static Color get shadow => _p(0xFF0F172A, 0xFF000000);

  /// Veil behind dialogs.
  static Color get barrier => _p(0x66212121, 0x99000000);

  /// Warning and notice cards.
  static Color get notice => _p(0xFFFFF7ED, 0xFF2A2119);
  static Color get errorFill => _p(0xFFFEF2F2, 0xFF2C1A1A);
}

/// The app's font (My Wallet's). Document pages keep Inter, as on the website, so text wraps the same.
const kUiFont = 'Manrope';
const kHeadingFont = kUiFont;

/// Veil behind dialogs.
Color get kDialogBarrier => AppColors.barrier;

TextStyle heading(double size, {Color? color, FontWeight weight = FontWeight.w800}) =>
    TextStyle(fontFamily: kHeadingFont, fontSize: size, fontWeight: weight, color: color ?? AppColors.deep, height: 1.2);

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
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: kUiFont);
  final round20 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  final round14 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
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
        borderRadius: BorderRadius.circular(16),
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
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppColors.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppColors.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppColors.primary, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.onPrimary,
        minimumSize: const Size.fromHeight(52),
        shape: round14,
        textStyle: heading(16, color: AppColors.onPrimary, weight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: AppColors.soft.withValues(alpha: 0.6),
        minimumSize: const Size.fromHeight(52),
        foregroundColor: AppColors.primaryDeep,
        side: BorderSide(color: AppColors.lavender.withValues(alpha: 0.55), width: 1.2),
        shape: round14,
        textStyle: heading(15, weight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.primaryDeep,
        textStyle: const TextStyle(fontFamily: kUiFont, fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: AppColors.pill,
      foregroundColor: AppColors.onPill,
      elevation: 3,
      extendedTextStyle: TextStyle(fontFamily: kUiFont, fontSize: 15.5, fontWeight: FontWeight.w600, color: AppColors.onPill),
      shape: const StadiumBorder(),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.sheet,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titleTextStyle: heading(19),
      contentTextStyle: TextStyle(fontFamily: kUiFont, fontSize: 15, height: 1.45, color: AppColors.ink),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: AppColors.sheet,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: AppColors.sheet,
      shape: round20,
      surfaceTintColor: Colors.transparent,
      textStyle: TextStyle(fontFamily: kUiFont, fontSize: 15, color: AppColors.ink),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.field,
      selectedColor: AppColors.soft,
      side: BorderSide(color: AppColors.line),
      labelStyle: TextStyle(fontFamily: kUiFont, color: AppColors.ink),
      checkmarkColor: AppColors.primaryDeep,
    ),
    snackBarTheme: SnackBarThemeData(shape: round20, behavior: SnackBarBehavior.floating),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: AppColors.primary),
  );
}
