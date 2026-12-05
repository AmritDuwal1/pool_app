import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'theme.dart';

/// The Velvet Break emblem: a velvet disc inside a brass ring with a cue
/// ball "breaking" through it.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 96});
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: BrandPainter());
}

/// Paints the brand mark into a square; also renders the app icon and
/// splash images (tool/render_branding_test.dart).
class BrandPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    canvas.drawCircle(c, r, Paint()..shader = AppColors.goldGradient.createShader(Rect.fromCircle(center: c, radius: r)));
    canvas.drawCircle(
      c,
      r * 0.86,
      Paint()
        ..shader = ui.Gradient.radial(
          c.translate(-r * 0.2, -r * 0.25),
          r,
          const [Color(0xFF6C2BD9), Color(0xFF3B1478), Color(0xFF1A0838)],
          const [0, 0.55, 1],
        ),
    );
    // Velvet sheen.
    final sheen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.04
      ..color = Colors.white.withValues(alpha: 0.08);
    for (var k = 0; k < 4; k++) {
      canvas.drawArc(Rect.fromCircle(center: c, radius: r * (0.35 + k * 0.13)), math.pi * 1.1, math.pi * 0.5, false, sheen);
    }
    // Cue ball breaking out of the disc.
    final ball = c.translate(r * 0.3, r * 0.28);
    final br = r * 0.34;
    canvas.drawCircle(ball.translate(br * 0.12, br * 0.18), br, Paint()..color = const Color(0x66000000));
    canvas.drawCircle(
      ball,
      br,
      Paint()
        ..shader = ui.Gradient.radial(
          ball.translate(-br * 0.35, -br * 0.4),
          br * 1.5,
          const [Colors.white, Color(0xFFE9E4D6), Color(0xFF9F998A)],
          const [0, 0.5, 1],
        ),
    );
    // Motion streaks.
    final streak = Paint()
      ..color = AppColors.goldLight.withValues(alpha: 0.85)
      ..strokeWidth = r * 0.06
      ..strokeCap = StrokeCap.round;
    for (var k = -1; k <= 1; k++) {
      final o = Offset(-br * 0.9, br * 0.9) / 1.4;
      final start = ball + o * 1.5 + Offset(k * br * 0.45, k * br * 0.45);
      canvas.drawLine(start, start + o * (1.2 - k.abs() * 0.4), streak);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Small table illustration used on tier cards.
class MiniTable extends StatelessWidget {
  const MiniTable({super.key, required this.cloth, required this.accent});
  final Color cloth;
  final Color accent;

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _MiniTablePainter(cloth, accent), size: Size.infinite);
}

class _MiniTablePainter extends CustomPainter {
  _MiniTablePainter(this.cloth, this.accent);
  final Color cloth;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final w = math.min(size.width, size.height * 1.9);
    final h = w / 1.9;
    final rect = Rect.fromCenter(center: size.center(Offset.zero), width: w, height: h);
    final rail = h * 0.1;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(rail)),
      Paint()..shader = ui.Gradient.linear(rect.topLeft, rect.bottomRight, const [Color(0xFF5A321C), Color(0xFF2E180C)]),
    );
    final inner = rect.deflate(rail);
    canvas.drawRect(
      inner,
      Paint()
        ..shader = ui.Gradient.radial(inner.center, inner.width * 0.6, [
          Color.lerp(cloth, Colors.white, 0.12)!,
          Color.lerp(cloth, Colors.black, 0.25)!,
        ]),
    );
    final pr = rail * 0.55;
    for (final p in [inner.topLeft, inner.topCenter, inner.topRight, inner.bottomLeft, inner.bottomCenter, inner.bottomRight]) {
      canvas.drawCircle(p, pr, Paint()..color = Colors.black);
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(1), Radius.circular(rail)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = accent.withValues(alpha: 0.6),
    );
    // A racked triangle of dots.
    final dot = Paint()..color = Colors.white.withValues(alpha: 0.85);
    final s = h * 0.055;
    final apex = Offset(inner.left + inner.width * 0.7, inner.center.dy);
    for (var row = 0; row < 4; row++) {
      for (var k = 0; k <= row; k++) {
        canvas.drawCircle(apex + Offset(row * s * 1.75, (k - row / 2) * s * 2.05), s * 0.95, dot);
      }
    }
    canvas.drawCircle(Offset(inner.left + inner.width * 0.25, inner.center.dy), s, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _MiniTablePainter oldDelegate) => oldDelegate.cloth != cloth || oldDelegate.accent != accent;
}
