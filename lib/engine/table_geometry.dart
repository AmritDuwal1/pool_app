import 'dart:math' as math;
import 'dart:typed_data';

import 'constants.dart';

/// Table geometry, mirrored from `backend/game_engine/table.py`.
///
/// Origin at the table centre, x along the long axis, y up (the renderer
/// flips y). The cushion outline is a closed counter-clockwise polygon that
/// includes the pocket jaws and backs, so balls can never leave the table.
///
/// Pocket indices:
/// ```
///   0 ---------- 1 ---------- 2     (y = +halfWidth)
///   5 ---------- 4 ---------- 3     (y = -halfWidth)
/// ```
class Pocket {
  const Pocket(this.x, this.y, this.radius, this.mouthX, this.mouthY);
  final double x;
  final double y;
  final double radius;
  final double mouthX;
  final double mouthY;

  bool get isSide => x == 0.0;
}

class TableGeometry {
  TableGeometry({
    this.halfLength = 0.9,
    this.halfWidth = 0.45,
    double cornerMouth = 0.12,
    double sideMouth = 0.13,
    double cornerJawLength = 0.075,
    double sideJawLength = 0.06,
    double cornerCaptureInset = 0.0035,
    double cornerCaptureRadius = 0.042,
    double sideCaptureDepth = 0.035,
    double sideCaptureRadius = 0.04,
  }) {
    final lx = halfLength;
    final ly = halfWidth;
    final c = cornerMouth * sqrtHalf;
    final sh = sideMouth * 0.5;
    final jc = cornerJawLength;
    final js = sideJawLength;
    cornerCut = c;
    sideHalfMouth = sh;

    final verts = <List<double>>[];
    final tipList = <List<double>>[];
    void add(double x, double y, [bool tip = false]) {
      verts.add([x, y]);
      if (tip) tipList.add([x, y]);
    }

    final h5x = -lx + c;
    final h5y = -ly;
    add(h5x, h5y, true);
    // Bottom side pocket (4).
    add(-sh, -ly, true);
    add(-sh + js * sideJawX, -ly - js * sideJawY);
    add(sh - js * sideJawX, -ly - js * sideJawY);
    add(sh, -ly, true);
    // Bottom-right corner (3).
    add(lx - c, -ly, true);
    add(lx - c + jc * cornerJawX, -ly - jc * cornerJawY);
    add(lx + jc * cornerJawY, -ly + c - jc * cornerJawX);
    add(lx, -ly + c, true);
    // Top-right corner (2).
    add(lx, ly - c, true);
    add(lx + jc * cornerJawY, ly - c + jc * cornerJawX);
    add(lx - c + jc * cornerJawX, ly + jc * cornerJawY);
    add(lx - c, ly, true);
    // Top side pocket (1).
    add(sh, ly, true);
    add(sh - js * sideJawX, ly + js * sideJawY);
    add(-sh + js * sideJawX, ly + js * sideJawY);
    add(-sh, ly, true);
    // Top-left corner (0).
    add(-lx + c, ly, true);
    add(-lx + c - jc * cornerJawX, ly + jc * cornerJawY);
    add(-lx - jc * cornerJawY, ly - c + jc * cornerJawX);
    add(-lx, ly - c, true);
    // Bottom-left corner (5).
    add(-lx, -ly + c, true);
    add(-lx - jc * cornerJawY, -ly + c - jc * cornerJawX);
    add(h5x - jc * cornerJawX, h5y - jc * cornerJawY);

    vertices = verts;
    final n = verts.length;
    segAx = Float64List(n);
    segAy = Float64List(n);
    segUx = Float64List(n);
    segUy = Float64List(n);
    segNx = Float64List(n);
    segNy = Float64List(n);
    segLen = Float64List(n);
    for (var i = 0; i < n; i++) {
      final ax = verts[i][0];
      final ay = verts[i][1];
      final bx = verts[(i + 1) % n][0];
      final by = verts[(i + 1) % n][1];
      final dx = bx - ax;
      final dy = by - ay;
      final length = math.sqrt(dx * dx + dy * dy);
      final ux = dx / length;
      final uy = dy / length;
      segAx[i] = ax;
      segAy[i] = ay;
      segLen[i] = length;
      segUx[i] = ux;
      segUy[i] = uy;
      segNx[i] = -uy;
      segNy[i] = ux;
    }
    tipX = Float64List(tipList.length);
    tipY = Float64List(tipList.length);
    for (var i = 0; i < tipList.length; i++) {
      tipX[i] = tipList[i][0];
      tipY[i] = tipList[i][1];
    }

    final ci = cornerCaptureInset;
    final cr = cornerCaptureRadius;
    final sd = sideCaptureDepth;
    final sr = sideCaptureRadius;
    final hc = c * 0.5;
    pockets = [
      Pocket(-lx + ci, ly - ci, cr, -lx + hc, ly - hc),
      Pocket(0.0, ly + sd, sr, 0.0, ly),
      Pocket(lx - ci, ly - ci, cr, lx - hc, ly - hc),
      Pocket(lx - ci, -ly + ci, cr, lx - hc, -ly + hc),
      Pocket(0.0, -ly - sd, sr, 0.0, -ly),
      Pocket(-lx + ci, -ly + ci, cr, -lx + hc, -ly + hc),
    ];
    pocketX = Float64List.fromList([for (final p in pockets) p.x]);
    pocketY = Float64List.fromList([for (final p in pockets) p.y]);
    pocketR = Float64List.fromList([for (final p in pockets) p.radius]);

    safeX = lx - 0.1;
    safeY = ly - 0.1;
    footSpotX = lx * 0.5;
    headSpotX = -lx * 0.5;
    headStringX = -lx * 0.5;
  }

  final double halfLength;
  final double halfWidth;
  final double ballRadius = r;
  late final double cornerCut;
  late final double sideHalfMouth;
  late final List<List<double>> vertices;
  late final Float64List segAx, segAy, segUx, segUy, segNx, segNy, segLen;
  late final Float64List tipX, tipY;
  late final List<Pocket> pockets;
  late final Float64List pocketX, pocketY, pocketR;
  late final double safeX, safeY;
  late final double footSpotX, headSpotX, headStringX;

  int get segmentCount => segAx.length;

  bool isInsidePlayArea(double x, double y) {
    final rr = ballRadius;
    return -halfLength + rr <= x && x <= halfLength - rr && -halfWidth + rr <= y && y <= halfWidth - rr;
  }

  static final TableGeometry standard = TableGeometry();
}
