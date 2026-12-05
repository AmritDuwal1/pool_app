import 'dart:math' as math;

import 'ball_set.dart';
import 'constants.dart';
import 'table_geometry.dart';

/// Where the cue ball would travel for an aim direction: the guideline.
///
/// Pure geometry (straight lines, cushion reflections); spin and friction
/// are ignored, exactly like the aiming aids in most pool games.
class AimPrediction {
  AimPrediction({
    required this.path,
    this.hitBall,
    this.ghostX,
    this.ghostY,
    this.objDirX,
    this.objDirY,
    this.cueDirX,
    this.cueDirY,
    this.pocket,
  });

  /// Cue-ball centre polyline: start, cushion bounce points, end point.
  final List<(double, double)> path;

  /// First ball the cue ball would touch.
  final int? hitBall;

  /// Cue-ball centre at the moment of contact (the "ghost ball").
  final double? ghostX, ghostY;

  /// Direction the object ball would travel.
  final double? objDirX, objDirY;

  /// Direction the cue ball would deflect along (90-degree rule).
  final double? cueDirX, cueDirY;

  /// Set when the cue ball would run straight into a pocket.
  final int? pocket;
}

AimPrediction predictAim(BallSet balls, double dirX, double dirY, {TableGeometry? table, int bounces = 1, double maxDistance = 4.0}) {
  final t = table ?? TableGeometry.standard;
  final len = math.sqrt(dirX * dirX + dirY * dirY);
  var dx = dirX / len;
  var dy = dirY / len;
  var px = balls.x[cueBall];
  var py = balls.y[cueBall];
  final path = <(double, double)>[(px, py)];
  var remaining = maxDistance;

  for (var leg = 0; leg <= bounces; leg++) {
    final hit = traceBall(balls, t, px, py, dx, dy, maxDistance: remaining);
    final best = hit.distance;
    final index = hit.index;

    final ex = px + dx * best;
    final ey = py + dy * best;
    path.add((ex, ey));
    remaining -= best;

    switch (hit.kind) {
      case RayHitKind.ball:
        final bx = balls.x[index], by = balls.y[index];
        var nx = bx - ex, ny = by - ey;
        final nl = math.sqrt(nx * nx + ny * ny);
        nx /= nl;
        ny /= nl;
        final along = dx * nx + dy * ny;
        var cx = dx - along * nx, cy = dy - along * ny;
        final cl = math.sqrt(cx * cx + cy * cy);
        final hasDeflect = cl > 1e-3;
        return AimPrediction(
          path: path,
          hitBall: index,
          ghostX: ex,
          ghostY: ey,
          objDirX: nx,
          objDirY: ny,
          cueDirX: hasDeflect ? cx / cl : null,
          cueDirY: hasDeflect ? cy / cl : null,
        );
      case RayHitKind.cushion:
      case RayHitKind.tip:
        if (leg == bounces) return AimPrediction(path: path);
        double nx, ny;
        if (hit.kind == RayHitKind.cushion) {
          nx = t.segNx[index];
          ny = t.segNy[index];
        } else {
          nx = ex - t.tipX[index];
          ny = ey - t.tipY[index];
          final l = math.sqrt(nx * nx + ny * ny);
          nx /= l;
          ny /= l;
        }
        final dn = dx * nx + dy * ny;
        dx -= 2 * dn * nx;
        dy -= 2 * dn * ny;
        px = ex;
        py = ey;
      case RayHitKind.pocket:
        return AimPrediction(path: path, pocket: index);
      case RayHitKind.none:
        return AimPrediction(path: path);
    }
  }
  return AimPrediction(path: path);
}

/// What a rolling ball meets first.
enum RayHitKind { none, ball, cushion, tip, pocket }

class RayHit {
  const RayHit(this.distance, this.kind, this.index);

  /// How far the ball's centre travels before the contact.
  final double distance;
  final RayHitKind kind;

  /// Ball id, cushion segment, jaw tip or pocket, depending on [kind].
  final int index;
}

/// Traces a ball centred at (px, py) rolling along the unit direction
/// (dx, dy) in a straight line, up to [maxDistance]. Balls in [ignore] are
/// passed through.
RayHit traceBall(
  BallSet balls,
  TableGeometry t,
  double px,
  double py,
  double dx,
  double dy, {
  Set<int> ignore = const {cueBall},
  double maxDistance = 4.0,
}) {
  var best = maxDistance;
  var kind = RayHitKind.none;
  var index = -1;

  for (var i = 0; i < numBalls; i++) {
    if (!balls.active[i] || ignore.contains(i)) continue;
    final hit = _rayCircle(px, py, dx, dy, balls.x[i], balls.y[i], twoR);
    if (hit != null && hit < best) {
      best = hit;
      kind = RayHitKind.ball;
      index = i;
    }
  }
  for (var s = 0; s < t.segmentCount; s++) {
    final nx = t.segNx[s], ny = t.segNy[s];
    final vn = dx * nx + dy * ny;
    if (vn >= 0) continue;
    final dist = (px - t.segAx[s]) * nx + (py - t.segAy[s]) * ny - r;
    if (dist < -r) continue;
    final hit = math.max(0.0, dist / -vn);
    if (hit >= best) continue;
    final proj = (px + dx * hit - t.segAx[s]) * t.segUx[s] + (py + dy * hit - t.segAy[s]) * t.segUy[s];
    if (proj < 0 || proj > t.segLen[s]) continue;
    best = hit;
    kind = RayHitKind.cushion;
    index = s;
  }
  for (var k = 0; k < t.tipX.length; k++) {
    final hit = _rayCircle(px, py, dx, dy, t.tipX[k], t.tipY[k], r);
    if (hit != null && hit < best) {
      best = hit;
      kind = RayHitKind.tip;
      index = k;
    }
  }
  for (var k = 0; k < t.pockets.length; k++) {
    final p = t.pockets[k];
    final hit = _rayCircle(px, py, dx, dy, p.x, p.y, p.radius);
    if (hit != null && hit < best) {
      best = hit;
      kind = RayHitKind.pocket;
      index = k;
    }
  }
  return RayHit(best, kind, index);
}

/// Distance along the unit ray to where a point at (cx, cy) comes within
/// [radius], or null if it never does.
double? _rayCircle(double px, double py, double dx, double dy, double cx, double cy, double radius) {
  final mx = px - cx, my = py - cy;
  final b = mx * dx + my * dy;
  final c = mx * mx + my * my - radius * radius;
  if (c > 0 && b > 0) return null;
  final disc = b * b - c;
  if (disc < 0) return null;
  final t = -b - math.sqrt(disc);
  return t < 0 ? 0.0 : t;
}

/// True when no ball (other than [ignore] ids) lies within [clearance] of the
/// segment from (ax, ay) to (bx, by).
bool pathClear(BallSet balls, double ax, double ay, double bx, double by, Set<int> ignore, {double clearance = twoR}) {
  final dx = bx - ax, dy = by - ay;
  final l2 = dx * dx + dy * dy;
  for (var i = 0; i < numBalls; i++) {
    if (!balls.active[i] || ignore.contains(i)) continue;
    final px = balls.x[i] - ax, py = balls.y[i] - ay;
    var t = l2 == 0 ? 0.0 : (px * dx + py * dy) / l2;
    t = t.clamp(0.0, 1.0);
    final qx = px - dx * t, qy = py - dy * t;
    if (qx * qx + qy * qy < clearance * clearance) return false;
  }
  return true;
}
