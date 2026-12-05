import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../models/models.dart';

/// Draws a cue lying along +x from its tip (x = 0) to the butt, in metres.
/// Callers translate/rotate/scale the canvas.
class CueArt {
  static const length = 1.45;
  static const tipR = 0.0062;
  static const buttR = 0.0145;

  static double radiusAt(double x) => tipR + (buttR - tipR) * (x / length);

  static Path _section(double x0, double x1) => Path()
    ..moveTo(x0, -radiusAt(x0))
    ..lineTo(x1, -radiusAt(x1))
    ..lineTo(x1, radiusAt(x1))
    ..lineTo(x0, radiusAt(x0))
    ..close();

  /// Paints the cue in its own frame. [shadow] adds a soft drop shadow.
  static void paint(Canvas canvas, CueDesign design, {bool shadow = true, double opacity = 1.0}) {
    final whole = _section(0, length);
    if (shadow) {
      canvas.save();
      canvas.translate(0.006, 0.016);
      canvas.drawPath(
        whole,
        Paint()
          ..color = Color.fromRGBO(0, 0, 0, 0.32 * opacity)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.006),
      );
      canvas.restore();
    }

    Color o(Color c) => c.withValues(alpha: c.a * opacity);
    void fill(double x0, double x1, Color c) => canvas.drawPath(_section(x0, x1), Paint()..color = o(c));

    const ferruleEnd = 0.03, shaftEnd = 0.72, jointEnd = 0.735, forearmEnd = 1.08, wrapEnd = 1.31;
    fill(0, 0.009, const Color(0xFF2F5FA8));
    fill(0.009, ferruleEnd, const Color(0xFFF3EEE2));
    canvas.drawPath(
      _section(ferruleEnd, shaftEnd),
      Paint()
        ..shader = ui.Gradient.linear(const Offset(ferruleEnd, 0), const Offset(shaftEnd, 0), [
          o(Color.lerp(design.shaft, Colors.white, 0.18)!),
          o(design.shaft),
        ]),
    );
    fill(shaftEnd, jointEnd, Color.lerp(design.accent, Colors.white, 0.25)!);
    fill(jointEnd, forearmEnd, design.butt);

    // Forearm decoration.
    canvas.save();
    canvas.clipPath(_section(jointEnd, forearmEnd));
    final accent = Paint()..color = o(design.accent);
    switch (design.pattern) {
      case 'rings':
        for (final x in [0.78, 0.86, 0.94, 1.02]) {
          canvas.drawRect(Rect.fromLTRB(x, -0.02, x + 0.006, 0.02), accent);
        }
      case 'split':
        for (final y in [-1.0, 0.0, 1.0]) {
          final w = radiusAt(forearmEnd);
          final p = Path()
            ..moveTo(forearmEnd, y * w - w * 0.55)
            ..lineTo(0.79, y * w)
            ..lineTo(forearmEnd, y * w + w * 0.55)
            ..close();
          canvas.drawPath(p, accent);
        }
      case 'flame':
        final glow = Paint()
          ..shader = ui.Gradient.linear(const Offset(forearmEnd, 0), const Offset(0.80, 0), [
            o(design.accent),
            o(Color.lerp(design.accent, Colors.yellow, 0.5)!.withValues(alpha: 0.0)),
          ]);
        for (final y in [-0.009, 0.0, 0.009]) {
          final p = Path()
            ..moveTo(forearmEnd, y - 0.005)
            ..quadraticBezierTo(0.97, y - 0.009, 0.92, y + 0.002)
            ..quadraticBezierTo(0.88, y + 0.006, 0.82, y)
            ..quadraticBezierTo(0.90, y + 0.004, 0.95, y + 0.0)
            ..quadraticBezierTo(1.0, y + 0.007, forearmEnd, y + 0.005)
            ..close();
          canvas.drawPath(p, glow);
        }
      case 'inlay':
        for (final x in [0.80, 0.90, 1.0]) {
          final p = Path()
            ..moveTo(x - 0.022, 0)
            ..lineTo(x, -0.0065)
            ..lineTo(x + 0.022, 0)
            ..lineTo(x, 0.0065)
            ..close();
          canvas.drawPath(p, accent);
          canvas.drawCircle(Offset(x + 0.04, 0), 0.0022, accent);
        }
      case 'carbon':
        final weave = Paint()
          ..color = o(design.accent.withValues(alpha: 0.35))
          ..strokeWidth = 0.0012;
        for (var x = jointEnd; x < forearmEnd + 0.03; x += 0.012) {
          canvas.drawLine(Offset(x, -0.02), Offset(x - 0.02, 0.02), weave);
          canvas.drawLine(Offset(x - 0.02, -0.02), Offset(x, 0.02), weave);
        }
      default:
        break;
    }
    canvas.restore();

    // Wrap with fine diagonal texture.
    fill(forearmEnd, wrapEnd, Color.lerp(design.butt, Colors.black, 0.55)!);
    canvas.save();
    canvas.clipPath(_section(forearmEnd, wrapEnd));
    final line = Paint()
      ..color = o(const Color(0x22FFFFFF))
      ..strokeWidth = 0.0009;
    for (var x = forearmEnd; x < wrapEnd + 0.03; x += 0.0065) {
      canvas.drawLine(Offset(x, -0.02), Offset(x - 0.012, 0.02), line);
    }
    canvas.restore();
    fill(wrapEnd, wrapEnd + 0.008, design.accent);
    fill(wrapEnd + 0.008, length - 0.018, design.butt);
    fill(length - 0.018, length, const Color(0xFF0E0E0E));

    // Roundness: dark edges, a soft highlight above the centre line.
    canvas.drawPath(
      whole,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, -buttR),
          const Offset(0, buttR),
          [
            Color.fromRGBO(0, 0, 0, 0.35 * opacity),
            Color.fromRGBO(255, 255, 255, 0.28 * opacity),
            Color.fromRGBO(255, 255, 255, 0.0),
            Color.fromRGBO(0, 0, 0, 0.45 * opacity),
          ],
          const [0.0, 0.32, 0.55, 1.0],
        ),
    );
  }

  /// Paints a cue whose tip sits at [tip] (screen px) pointing along
  /// [shotAngle] (screen radians, the direction the cue ball will travel).
  static void paintAt(Canvas canvas, Offset tip, double shotAngle, double pxPerMetre, CueDesign design, {double opacity = 1}) {
    canvas.save();
    canvas.translate(tip.dx, tip.dy);
    canvas.rotate(shotAngle + math.pi);
    canvas.scale(pxPerMetre);
    paint(canvas, design, opacity: opacity);
    canvas.restore();
  }
}

/// Horizontal cue preview for the shop.
class CuePreview extends StatelessWidget {
  const CuePreview({super.key, required this.design, this.height = 26});
  final CueDesign design;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: CustomPaint(painter: _CuePreviewPainter(design), size: Size.infinite),
  );
}

class _CuePreviewPainter extends CustomPainter {
  _CuePreviewPainter(this.design);
  final CueDesign design;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / (CueArt.length + 0.02);
    canvas.save();
    canvas.translate(size.width - 0.01 * scale, size.height / 2);
    canvas.rotate(math.pi);
    canvas.scale(scale);
    CueArt.paint(canvas, design, shadow: false);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CuePreviewPainter oldDelegate) => oldDelegate.design != design;
}
