import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app/theme.dart';

/// Nestiy's poses (the official 3D renders, brand/nestiy/3d).
enum NestiyPose { front, hello, sleeping, thinking, oops, celebrate, working, idea, wink, talking, pointing, flying }

/// Nestiy, the Smart Office assistant.
class Nestiy extends StatelessWidget {
  const Nestiy(this.pose, {super.key, this.size = 140});
  final NestiyPose pose;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset('assets/nestiy/${pose.name}.webp', width: size, height: size, filterQuality: FilterQuality.medium);
  }
}

/// The page background: white fading to soft grey by day, the twilight night (navy
/// with a soft violet glow at the top) in the dark theme.
class FairyBackdrop extends StatelessWidget {
  const FairyBackdrop({super.key, required this.child, this.sparkles = false});
  final Widget child;

  /// A few stars in the dark theme.
  final bool sparkles;

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: dark
            ? const RadialGradient(center: Alignment(0, -1.1), radius: 1.5, colors: [Color(0xFF1B2257), Color(0xFF0E1230)])
            : LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [AppColors.skyTop, AppColors.skyMid, AppColors.skyBottom],
                stops: const [0, 0.3, 1],
              ),
      ),
      child: dark && sparkles ? CustomPaint(painter: _StarPainter(), child: child) : child,
    );
  }
}

class _StarPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(7);
    for (var i = 0; i < 30; i++) {
      final p = Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height);
      canvas.drawCircle(p, 0.6 + rnd.nextDouble(), Paint()..color = const Color(0xFFFFF6E6).withValues(alpha: 0.35 + rnd.nextDouble() * 0.35));
    }
  }

  @override
  bool shouldRepaint(_StarPainter old) => false;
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

/// A white card with a soft shadow.
class GlassCard extends StatelessWidget {
  const GlassCard({super.key, required this.child, this.padding = const EdgeInsets.all(18), this.onTap, this.radius = 26});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: cardShadow(),
      ),
      child: Material(
        color: AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(color: AppColors.cardRim),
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

/// The soft shadow under cards.
List<BoxShadow> cardShadow() => AppColors.dark
    ? const [BoxShadow(color: Color(0x73000000), blurRadius: 24, offset: Offset(0, 6))]
    : [
        BoxShadow(color: AppColors.shadow.withValues(alpha: 0.10), blurRadius: 22, offset: const Offset(0, 6)),
        BoxShadow(color: AppColors.shadow.withValues(alpha: 0.06), blurRadius: 3, offset: const Offset(0, 1)),
      ];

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
              boxShadow: cardShadow(),
            ),
            child: Text(text, style: TextStyle(color: AppColors.ink, height: 1.4, fontSize: 14.5)),
          ),
        ),
      ],
    );
  }
}
