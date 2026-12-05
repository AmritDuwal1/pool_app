import 'dart:math' as math;
import 'dart:typed_data';

import '../engine/engine.dart';

/// Visual rotation of every ball (row-major 3x3, ball-local -> table frame,
/// z out of the cloth towards the camera). Purely cosmetic: integrated from
/// how far each ball moved on screen, assuming it rolls without slipping.
class BallOrientations {
  BallOrientations([math.Random? rng]) {
    reset(rng ?? math.Random());
  }

  final List<Float64List> m = List.generate(numBalls, (_) => Float64List(9));
  final _lastX = Float64List(numBalls);
  final _lastY = Float64List(numBalls);
  final _hasLast = List<bool>.filled(numBalls, false);
  int _updates = 0;

  /// Numbers face up, each ball turned a little about the vertical axis.
  void reset(math.Random rng) {
    for (var i = 0; i < numBalls; i++) {
      final a = (rng.nextDouble() - 0.5) * 0.9;
      final c = math.cos(a), s = math.sin(a);
      m[i].setAll(0, [c, -s, 0, s, c, 0, 0, 0, 1]);
      _hasLast[i] = false;
    }
  }

  void forget(int i) => _hasLast[i] = false;

  /// Rolls ball [i] to (x, y).
  void moveTo(int i, double x, double y) {
    if (!_hasLast[i]) {
      _lastX[i] = x;
      _lastY[i] = y;
      _hasLast[i] = true;
      return;
    }
    final dx = x - _lastX[i];
    final dy = y - _lastY[i];
    _lastX[i] = x;
    _lastY[i] = y;
    final d = math.sqrt(dx * dx + dy * dy);
    if (d < 1e-7) return;
    if (d > 0.3) return; // teleport (re-spot, re-rack): don't spin wildly
    final kx = -dy / d, ky = dx / d;
    final angle = d / ballRadius;
    final c = math.cos(angle), s = math.sin(angle), t = 1 - c;
    final r00 = c + t * kx * kx, r01 = t * kx * ky, r02 = s * ky;
    final r10 = t * kx * ky, r11 = c + t * ky * ky, r12 = -s * kx;
    final r20 = -s * ky, r21 = s * kx, r22 = c;
    final a = m[i];
    final n = Float64List(9);
    for (var col = 0; col < 3; col++) {
      final a0 = a[col], a1 = a[3 + col], a2 = a[6 + col];
      n[col] = r00 * a0 + r01 * a1 + r02 * a2;
      n[3 + col] = r10 * a0 + r11 * a1 + r12 * a2;
      n[6 + col] = r20 * a0 + r21 * a1 + r22 * a2;
    }
    a.setAll(0, n);
    if (++_updates % 64 == 0) _orthonormalize(a);
  }

  static void _orthonormalize(Float64List a) {
    // Gram-Schmidt on the columns.
    var x0 = a[0], x1 = a[3], x2 = a[6];
    var l = math.sqrt(x0 * x0 + x1 * x1 + x2 * x2);
    x0 /= l;
    x1 /= l;
    x2 /= l;
    var y0 = a[1], y1 = a[4], y2 = a[7];
    final d = x0 * y0 + x1 * y1 + x2 * y2;
    y0 -= d * x0;
    y1 -= d * x1;
    y2 -= d * x2;
    l = math.sqrt(y0 * y0 + y1 * y1 + y2 * y2);
    y0 /= l;
    y1 /= l;
    y2 /= l;
    final z0 = x1 * y2 - x2 * y1, z1 = x2 * y0 - x0 * y2, z2 = x0 * y1 - x1 * y0;
    a.setAll(0, [x0, y0, z0, x1, y1, z1, x2, y2, z2]);
  }
}
