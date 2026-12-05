import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../game_models.dart';

/// Draws pool balls as shaded spheres whose stripes and number discs rotate
/// in 3D with the ball's orientation matrix.
///
/// Surface features are "caps" (regions p.a > w on the unit sphere). A cap's
/// visible outline is the front arc of its boundary circle (an ellipse arc
/// under orthographic projection) closed along the silhouette, which is
/// computed exactly below, so no per-pixel work is needed.
class BallArt {
  BallArt._();
  static final instance = BallArt._();

  static const _numberFont = 22.0;
  final Map<int, TextPainter> _numbers = {};

  // Unit-ball paints; the canvas is scaled per ball so shaders are reused.
  final Paint _shadow = Paint()..shader = ui.Gradient.radial(Offset.zero, 1.0, const [Color(0x88000000), Color(0x00000000)]);
  final Paint _shade = Paint()
    ..shader = ui.Gradient.radial(
      const Offset(-0.36, -0.42),
      1.55,
      const [Color(0x40FFFFFF), Color(0x00FFFFFF), Color(0x1A000000), Color(0x80000000)],
      const [0.0, 0.32, 0.68, 1.0],
    );
  final Paint _spec = Paint()..shader = ui.Gradient.radial(const Offset(-0.38, -0.44), 0.26, const [Color(0xE6FFFFFF), Color(0x00FFFFFF)]);
  final Paint _rim = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.05
    ..color = const Color(0x40000000);
  final Paint _fill = Paint()..isAntiAlias = true;

  TextPainter _number(int n) => _numbers.putIfAbsent(
    n,
    () => TextPainter(
      text: TextSpan(
        text: '$n',
        style: const TextStyle(
          color: Color(0xFF111111),
          fontSize: _numberFont,
          fontWeight: FontWeight.w800,
          height: 1.0,
          letterSpacing: -1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(),
  );

  void paintShadow(Canvas canvas, Offset c, double rad, {double scale = 1}) {
    canvas.save();
    canvas.translate(c.dx + rad * 0.16, c.dy + rad * 0.22);
    canvas.scale(rad * 1.18 * scale);
    canvas.drawCircle(Offset.zero, 1.0, _shadow);
    canvas.restore();
  }

  /// [rot] maps ball-local axes to the table frame (y up, z to the camera).
  void paintBall(Canvas canvas, int id, Offset c, double rad, Float64List rot, {double darken = 0}) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(rad);

    final color = ballColor(id);
    _fill.color = id == 0 ? ballColors[0] : color;
    canvas.drawCircle(Offset.zero, 1.0, _fill);

    // Local axes in view space (x right, y down, z to the camera).
    final xx = rot[0], xy = -rot[3], xz = rot[6];
    final yx = rot[1], yy = -rot[4];
    final zx = rot[2], zy = -rot[5], zz = rot[8];

    _fill.color = ballColors[0];
    if (isStripe(id)) {
      // White caps around +-X leave the coloured band in between.
      for (final sign in const [1.0, -1.0]) {
        final cap = _capPath(xx * sign, xy * sign, xz * sign, 0.56);
        if (cap != null) canvas.drawPath(cap, _fill);
      }
    }

    if (id != 0) {
      for (final sign in const [1.0, -1.0]) {
        final ax = zx * sign, ay = zy * sign, az = zz * sign;
        final cap = _capPath(ax, ay, az, 0.905);
        if (cap == null) continue;
        canvas.drawPath(cap, _fill);
        if (az > 0.18) {
          // Text frame: right = +-X, down = -Y (keeps the glyph unmirrored).
          final tp = _number(id);
          final k = (id >= 10 ? 0.5 : 0.6) / _numberFont;
          final rx = xx * sign * k, ry = xy * sign * k;
          final dx = -yx * k, dy = -yy * k;
          canvas.save();
          canvas.transform(Float64List.fromList([rx, ry, 0, 0, dx, dy, 0, 0, 0, 0, 1, 0, ax, ay, 0, 1]));
          tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2 + 0.5));
          canvas.restore();
        }
      }
    } else {
      // A faint maker's dot so cue-ball spin is visible.
      _fill.color = const Color(0x55D3212C);
      for (final sign in const [1.0, -1.0]) {
        if (zz * sign > 0) canvas.drawCircle(Offset(zx * sign, zy * sign), 0.09 * (0.4 + 0.6 * zz.abs()), _fill);
      }
    }

    canvas.drawCircle(Offset.zero, 1.0, _shade);
    canvas.drawCircle(Offset.zero, 1.0, _spec);
    canvas.drawCircle(Offset.zero, 0.975, _rim);
    if (darken > 0) {
      _fill.color = Color.fromRGBO(0, 0, 0, darken.clamp(0.0, 1.0));
      canvas.drawCircle(Offset.zero, 1.0, _fill);
    }
    canvas.restore();
  }

  /// Visible part of the cap {p : p.a > w} on the unit sphere, in unit
  /// coordinates, or null if it is entirely on the far side.
  static Path? _capPath(double ax, double ay, double az, double w) {
    final axy = math.sqrt(ax * ax + ay * ay);
    final rho = math.sqrt(1 - w * w);
    if (w >= axy) {
      if (az <= 0) return null;
      // Entire boundary circle faces the camera: an ellipse.
      final ang = math.atan2(ay, ax);
      final cs = math.cos(ang), sn = math.sin(ang);
      final path = Path();
      const n = 28;
      for (var k = 0; k <= n; k++) {
        final th = k * 2 * math.pi / n;
        // Ellipse axes: rho*|az| along (cs, sn), rho across it.
        final u = rho * az * math.cos(th), v = rho * math.sin(th);
        final px = w * ax + u * cs - v * sn;
        final py = w * ay + u * sn + v * cs;
        k == 0 ? path.moveTo(px, py) : path.lineTo(px, py);
      }
      return path..close();
    }
    // Boundary crosses the silhouette. Frame: e1 in the screen plane,
    // e2 = a x e1. q(th) = w a + rho (cos th e1 + sin th e2).
    final e1x = -ay / axy, e1y = ax / axy;
    final e2x = -az * ax / axy, e2y = -az * ay / axy;
    final s0 = (-w * az / (rho * axy)).clamp(-1.0, 1.0);
    final tha = math.asin(s0);
    final thb = math.pi - tha;
    final path = Path();
    const n = 24;
    for (var k = 0; k <= n; k++) {
      final th = tha + (thb - tha) * k / n;
      final ct = math.cos(th), st = math.sin(th);
      final px = w * ax + rho * (ct * e1x + st * e2x);
      final py = w * ay + rho * (ct * e1y + st * e2y);
      k == 0 ? path.moveTo(px, py) : path.lineTo(px, py);
    }
    // Back along the silhouette, through the side the cap lies on.
    final phi0 = math.atan2(ay, ax);
    final alpha = math.acos((w / axy).clamp(-1.0, 1.0));
    final endX = w * ax + rho * (math.cos(thb) * e1x + math.sin(thb) * e2x);
    final endY = w * ay + rho * (math.cos(thb) * e1y + math.sin(thb) * e2y);
    var diff = math.atan2(endY, endX) - phi0;
    while (diff > math.pi) {
      diff -= 2 * math.pi;
    }
    while (diff < -math.pi) {
      diff += 2 * math.pi;
    }
    final from = diff >= 0 ? alpha : -alpha;
    const m = 14;
    for (var k = 0; k <= m; k++) {
      final phi = phi0 + from - 2 * from * k / m;
      path.lineTo(math.cos(phi), math.sin(phi));
    }
    return path..close();
  }
}
