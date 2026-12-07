import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The Glass theme (owner's choice, Dec 2026; the benchmark is My Wallet, docs/glass-theme in
/// nestiysg/mywallet): see-through glass cards on a calm page with a faint mint glow, glossy green
/// for the chosen thing and main buttons, and a floating frosted tab bar. The character is called Nestiy (drawn with Eggi's artwork).
///
/// The colours follow [dark], which [ThemeController] sets before the app rebuilds.
class AppColors {
  AppColors._();

  /// Whether the dark theme is showing.
  static bool dark = false;

  static Color _p(int light, int night) => Color(dark ? night : light);

  // Page background (the Glass theme's calm page; the glows are in GlassBackdrop).
  static Color get skyTop => _p(0xFFF4F7F5, 0xFF141A18);
  static Color get skyMid => _p(0xFFF4F7F5, 0xFF141A18);
  static Color get skyBottom => _p(0xFFF4F7F5, 0xFF141A18);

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

  /// Cards and their border (solid stand-ins; glass cards use [Glass.card]).
  static Color get card => _p(0xFFFFFFFF, 0xFF2A302D);
  static Color get cardRim => _p(0xFFFFFFFF, 0xFF3B423E);

  /// Sheets, dialogs, menus and bars that sit on top.
  static Color get sheet => _p(0xFFFFFFFF, 0xFF1C211E);

  /// The tab bar.
  static Color get bar => _p(0xFFFFFFFF, 0xFF1C211E);

  /// Floating buttons ("+ New"): Nestiy green, as in My Wallet.
  static Color get pill => _p(0xFF2E7D32, 0xFF4CAF50);
  static Color get onPill => const Color(0xFFFFFFFF);

  /// Text field background (the glass field).
  static Color get field => dark ? const Color(0xFF242A27) : Colors.white.withValues(alpha: 0.88);

  /// Soft shadow under cards and bars.
  static Color get shadow => _p(0xFF0F172A, 0xFF000000);

  /// Veil behind dialogs.
  static Color get barrier => _p(0x66212121, 0x99000000);

  /// Warning and notice cards.
  static Color get notice => _p(0xFFFFF7ED, 0xFF2A2119);
  static Color get errorFill => _p(0xFFFEF2F2, 0xFF2C1A1A);
}

/// The Glass theme's pieces (values from My Wallet's docs/glass-theme).
class Glass {
  Glass._();

  /// A glass tile (final Glass theme, Dec 2026): one plain colour, with the thickness in the
  /// rim ([GlassRim], no layout room, so fixed-height tiles never overflow). No shadow.
  /// Radius 22 for tiles, 24 for big cards, 20 for list cards, 16 for bars.
  static BoxDecoration card({double radius = 22}) => BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    color: AppColors.dark ? const Color(0xFF282E2B) : const Color(0xFFFBFCFB),
    border: GlassRim(dark: AppColors.dark),
  );

  /// A smaller glass square inside a glass card (a picture).
  static BoxDecoration inset({double radius = 18}) => BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    color: AppColors.dark ? const Color(0xFF353C38) : Colors.white.withValues(alpha: 0.85),
    boxShadow: [BoxShadow(color: AppColors.dark ? const Color(0xFF454C48) : Colors.white, spreadRadius: 1)],
  );

  /// A public holiday's card: a soft green-to-cream glass in the light theme, and a dark glass
  /// with a faint green-to-amber tint in the dark theme (owner, Dec 2026).
  static BoxDecoration holiday({double radius = 22}) => card(radius: radius).copyWith(
    color: null,
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: AppColors.dark
          ? const [Color(0xFF2B3830), Color(0xFF2E302A), Color(0xFF34301F)]
          : const [Color(0xFFE8F5E9), Color(0xFFF4F7EA), Color(0xFFFFF8E1)],
      stops: const [0, 0.5, 1],
    ),
  );

  /// A row inside a section's glass card.
  static Color get row => AppColors.dark ? const Color(0xFF272D2A) : Colors.white.withValues(alpha: 0.8);

  /// A bar's empty track.
  static Color get track => AppColors.dark ? const Color(0xFF3D4341) : const Color(0xFFE3E8E5);

  /// The bright status green (chips, bars).
  static Color get green => AppColors.dark ? const Color(0xFF5EE08A) : const Color(0xFF2E9B57);

  /// The chosen thing and main buttons: glossy green, dark enough for white text.
  static const gloss = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF6FD08B), Color(0xFF2F8F4E)]);

  /// The soft green glow under [gloss].
  static List<BoxShadow> get glow => [BoxShadow(color: const Color(0xFF2F8F4E).withValues(alpha: 0.45), blurRadius: 14, offset: const Offset(0, 4))];
}

/// The glass rim (My Wallet's final benchmark): a 1.6 px stroke graded top to bottom (in the
/// light theme with a fine darker line just outside) and a soft inner highlight under the top
/// edge. Its dimensions are zero, so it takes no layout room.
class GlassRim extends BoxBorder {
  const GlassRim({required this.dark});

  final bool dark;

  @override
  BorderSide get top => BorderSide.none;

  @override
  BorderSide get bottom => BorderSide.none;

  @override
  bool get isUniform => true;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  ShapeBorder scale(double t) => this;

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection, BoxShape shape = BoxShape.rectangle, BorderRadius? borderRadius}) {
    final radius = shape == BoxShape.circle ? BorderRadius.circular(rect.shortestSide / 2) : (borderRadius ?? BorderRadius.zero);
    Color w(double a) => (dark ? const Color(0xFFE8F0EA) : Colors.white).withValues(alpha: a);
    canvas.drawRRect(
      radius.toRRect(rect).deflate(0.8),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark ? [w(0.34), w(0.14), w(0.08), w(0.16)] : [w(1), w(0.95), w(0.85), w(1)],
          stops: const [0, 0.25, 0.7, 1],
        ).createShader(rect),
    );
    if (!dark) {
      canvas.drawRRect(
        radius.toRRect(rect).inflate(0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = const Color(0xFF1E5032).withValues(alpha: 0.08),
      );
    }
    canvas.drawRRect(
      radius.toRRect(rect).deflate(2.2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [w(dark ? 0.16 : 0.9), w(0)],
          stops: const [0, 0.22],
        ).createShader(rect),
    );
  }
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
        borderSide: BorderSide(color: AppColors.dark ? const Color(0xFF3B423E) : Colors.white),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppColors.primary, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style:
          FilledButton.styleFrom(
            backgroundColor: Colors.transparent,
            disabledBackgroundColor: AppColors.line,
            foregroundColor: AppColors.onPrimary,
            shadowColor: Colors.transparent,
            minimumSize: const Size.fromHeight(52),
            shape: round14,
            textStyle: heading(16, color: AppColors.onPrimary, weight: FontWeight.w700),
          ).copyWith(
            // The Glass theme's main buttons: the green gloss with its glow.
            backgroundBuilder: (context, states, child) => states.contains(WidgetState.disabled)
                ? child!
                : DecoratedBox(
                    decoration: BoxDecoration(gradient: Glass.gloss, borderRadius: BorderRadius.circular(14), boxShadow: Glass.glow),
                    child: child,
                  ),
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
      backgroundColor: const Color(0xFF3FA562),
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
