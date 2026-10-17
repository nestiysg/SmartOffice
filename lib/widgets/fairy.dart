import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app/theme.dart';

/// Nestiy's poses (renders of brand/nestiy, the official character).
enum NestiyPose { front, hello, sleeping, thinking, oops, celebrate, working, idea, wink }

/// Nestiy, the Smart Office assistant.
class Nestiy extends StatelessWidget {
  const Nestiy(this.pose, {super.key, this.size = 140});
  final NestiyPose pose;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset('assets/nestiy/${pose.name}.png', width: size, height: size, filterQuality: FilterQuality.medium);
  }
}

/// The website's backdrop: the soft fairy sky by day (blue to lavender-pink, with
/// sparkles and glows), the twilight night in the dark theme (navy to violet, with
/// stars and warm fairy-light glows).
class FairyBackdrop extends StatelessWidget {
  const FairyBackdrop({super.key, required this.child, this.sparkles = true});
  final Widget child;
  final bool sparkles;

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? const [Color(0xFF0B1029), Color(0xFF141A44), Color(0xFF241A4A), Color(0xFF2C1C4E)]
              : [AppColors.skyTop, AppColors.skyMid, AppColors.skyBottom],
          stops: dark ? const [0, 0.42, 0.78, 1] : const [0, 0.45, 1],
        ),
      ),
      child: CustomPaint(painter: _SparklePainter(dark: dark, sparkles: sparkles), child: child),
    );
  }
}

class _SparklePainter extends CustomPainter {
  _SparklePainter({required this.dark, required this.sparkles});
  final bool dark, sparkles;

  @override
  void paint(Canvas canvas, Size size) {
    void glow(Offset c, double r, Color color) {
      canvas.drawCircle(
        c,
        r,
        Paint()..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: c, radius: r)),
      );
    }

    if (dark) {
      // warm peach glow top right, violet on the left, teal low down (theme-fairy.css)
      glow(Offset(size.width * 0.9, -size.height * 0.04), size.width * 0.9, const Color(0x33FFBE82));
      glow(Offset(-size.width * 0.06, size.height * 0.3), size.width, const Color(0x33A08CFF));
      glow(Offset(size.width * 0.6, size.height * 1.08), size.width, const Color(0x2964BEDC));
    } else {
      glow(Offset(size.width * 0.15, size.height * 0.12), size.width * 0.45, Colors.white.withValues(alpha: 0.55));
      glow(Offset(size.width * 0.95, size.height * 0.55), size.width * 0.5, AppColors.pink.withValues(alpha: 0.22));
      glow(Offset(size.width * 0.1, size.height * 0.9), size.width * 0.45, AppColors.lavender.withValues(alpha: 0.18));
    }
    if (!sparkles) return;

    // stars / sparkles: same places every time (seeded), sparse so the screen stays clean
    final rnd = math.Random(7);
    final star = dark ? const Color(0xFFFFF6E6) : Colors.white;
    for (var i = 0; i < (dark ? 46 : 26); i++) {
      final p = Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height);
      final tint = dark && i % 3 == 0 ? const Color(0xFFDCD4FF) : star;
      canvas.drawCircle(p, (dark ? 0.6 : 0.8) + rnd.nextDouble() * (dark ? 1.2 : 1.6), Paint()..color = tint.withValues(alpha: dark ? 0.5 + rnd.nextDouble() * 0.4 : 0.85));
    }
    for (var i = 0; i < 7; i++) {
      final p = Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height);
      final c = dark ? (i.isEven ? const Color(0xFFFFD9A8) : const Color(0xFFC8BDF2)) : Colors.white;
      if (dark) glow(p, 14, c.withValues(alpha: 0.25));
      drawSparkle(canvas, p, 4 + rnd.nextDouble() * 5, c.withValues(alpha: 0.9));
    }
  }

  @override
  bool shouldRepaint(_SparklePainter old) => old.dark != dark || old.sparkles != sparkles;
}

/// A four-point twinkle.
void drawSparkle(Canvas canvas, Offset c, double r, Color color) {
  final k = r * 0.22;
  final path = Path()
    ..moveTo(c.dx, c.dy - r)
    ..quadraticBezierTo(c.dx + k, c.dy - k, c.dx + r, c.dy)
    ..quadraticBezierTo(c.dx + k, c.dy + k, c.dx, c.dy + r)
    ..quadraticBezierTo(c.dx - k, c.dy + k, c.dx - r, c.dy)
    ..quadraticBezierTo(c.dx - k, c.dy - k, c.dx, c.dy - r)
    ..close();
  canvas.drawPath(path, Paint()..color = color);
}

/// A white frosted card with a soft lavender shadow.
class GlassCard extends StatelessWidget {
  const GlassCard({super.key, required this.child, this.padding = const EdgeInsets.all(18), this.onTap, this.radius = 24});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [BoxShadow(color: AppColors.shadow.withValues(alpha: 0.16), blurRadius: 24, offset: const Offset(0, 8))],
      ),
      child: Material(
        color: AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(color: AppColors.cardRim, width: 1.2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// A soft "clay" tile with a gradient and an icon, for item kinds and Offices.
class ClayTile extends StatelessWidget {
  const ClayTile({super.key, required this.icon, required this.colors, this.size = 48});
  final IconData icon;
  final List<Color> colors;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.34),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
        boxShadow: [BoxShadow(color: colors.last.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 5))],
      ),
      child: Stack(
        children: [
          Positioned(
            left: size * 0.14,
            top: size * 0.1,
            child: Container(
              width: size * 0.42,
              height: size * 0.16,
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.35), borderRadius: BorderRadius.circular(size)),
            ),
          ),
          Center(
            child: Icon(icon, color: Colors.white, size: size * 0.52),
          ),
        ],
      ),
    );
  }
}

/// Nestiy with a short message: used for empty screens, errors and welcomes.
class NestiyMessage extends StatelessWidget {
  const NestiyMessage({super.key, required this.pose, required this.title, this.message, this.action, this.size = 150});
  final NestiyPose pose;
  final String title;
  final String? message;
  final Widget? action;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Nestiy(pose, size: size),
          const SizedBox(height: 6),
          Text(title, textAlign: TextAlign.center, style: heading(20)),
          if (message != null) ...[
            const SizedBox(height: 8),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted, height: 1.45, fontSize: 14.5),
            ),
          ],
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}

/// A speech bubble from Nestiy (the assistant greeting at the top of a screen).
class NestiyBubble extends StatelessWidget {
  const NestiyBubble({super.key, required this.text, this.pose = NestiyPose.hello});
  final String text;
  final NestiyPose pose;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Nestiy(pose, size: 84),
        const SizedBox(width: 4),
        Expanded(
          child: Container(
            margin: const EdgeInsets.only(bottom: 18),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20),
                bottomRight: Radius.circular(20),
                bottomLeft: Radius.circular(6),
              ),
              boxShadow: [BoxShadow(color: AppColors.shadow.withValues(alpha: 0.14), blurRadius: 18, offset: const Offset(0, 6))],
            ),
            child: Text(text, style: TextStyle(color: AppColors.ink, height: 1.4, fontSize: 14.5)),
          ),
        ),
      ],
    );
  }
}
