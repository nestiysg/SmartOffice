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

/// The soft fairy-sky background: blue to lavender-pink, with a few sparkles and glows.
class FairyBackdrop extends StatelessWidget {
  const FairyBackdrop({super.key, required this.child, this.sparkles = true});
  final Widget child;
  final bool sparkles;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.skyTop, AppColors.skyMid, AppColors.skyBottom],
          stops: [0, 0.45, 1],
        ),
      ),
      child: sparkles ? CustomPaint(painter: _SparklePainter(), child: child) : child,
    );
  }
}

class _SparklePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // soft glows
    void glow(Offset c, double r, Color color) {
      canvas.drawCircle(
        c,
        r,
        Paint()..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: c, radius: r)),
      );
    }

    glow(Offset(size.width * 0.15, size.height * 0.12), size.width * 0.45, Colors.white.withValues(alpha: 0.55));
    glow(Offset(size.width * 0.95, size.height * 0.55), size.width * 0.5, AppColors.pink.withValues(alpha: 0.22));
    glow(Offset(size.width * 0.1, size.height * 0.9), size.width * 0.45, AppColors.lavender.withValues(alpha: 0.18));

    // sparkles: same places every time (seeded), sparse so the screen stays clean
    final rnd = math.Random(7);
    final dot = Paint()..color = Colors.white.withValues(alpha: 0.85);
    for (var i = 0; i < 26; i++) {
      final p = Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height);
      canvas.drawCircle(p, 0.8 + rnd.nextDouble() * 1.6, dot);
    }
    for (var i = 0; i < 7; i++) {
      final p = Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height);
      drawSparkle(canvas, p, 4 + rnd.nextDouble() * 5, Colors.white.withValues(alpha: 0.9));
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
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
        boxShadow: [BoxShadow(color: const Color(0xFF8D8FC8).withValues(alpha: 0.16), blurRadius: 24, offset: const Offset(0, 8))],
      ),
      child: Material(
        color: Colors.white.withValues(alpha: 0.9),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.95), width: 1.2),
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
              style: const TextStyle(color: AppColors.muted, height: 1.45, fontSize: 14.5),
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
              color: Colors.white.withValues(alpha: 0.92),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20),
                bottomRight: Radius.circular(20),
                bottomLeft: Radius.circular(6),
              ),
              boxShadow: [BoxShadow(color: const Color(0xFF8D8FC8).withValues(alpha: 0.14), blurRadius: 18, offset: const Offset(0, 6))],
            ),
            child: Text(text, style: const TextStyle(color: AppColors.ink, height: 1.4, fontSize: 14.5)),
          ),
        ),
      ],
    );
  }
}
