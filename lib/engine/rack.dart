import 'dart:math' as math;

import 'ball_set.dart';
import 'constants.dart';
import 'table_geometry.dart';

/// Racking and spotting (mirrors `backend/game_engine/rack.py`).
///
/// Rack generation is random and need not match the server (online games use
/// the positions the server sends). [spotBall] is deterministic and mirrored
/// exactly because the rules engine depends on it.

List<int> rackLayout(math.Random rng) {
  final solids = [for (var i = 1; i <= 7; i++) i]..shuffle(rng);
  final stripes = [for (var i = 9; i <= 15; i++) i]..shuffle(rng);
  final cornerSolid = solids.removeLast();
  final cornerStripe = stripes.removeLast();
  final swap = rng.nextBool();
  final rest = [...solids, ...stripes]..shuffle(rng);
  final layout = List<int?>.filled(15, null);
  layout[4] = eightBall;
  layout[10] = swap ? cornerStripe : cornerSolid;
  layout[14] = swap ? cornerSolid : cornerStripe;
  var k = 0;
  for (var i = 0; i < 15; i++) {
    layout[i] ??= rest[k++];
  }
  return layout.cast<int>();
}

/// Object-ball positions for a frozen rack with a micron of jitter.
List<List<num>> rackPositions(math.Random rng, {TableGeometry? table, double gap = 0.0, double jitter = 0.000001}) {
  final t = table ?? TableGeometry.standard;
  final layout = rackLayout(rng);
  final spacing = 2.0 * ballRadius + gap;
  final out = <List<num>>[];
  var idx = 0;
  double jit() => (rng.nextDouble() * 2 - 1) * jitter;
  for (var row = 0; row < 5; row++) {
    for (var k = 0; k <= row; k++) {
      final x = t.footSpotX + row * spacing * halfSqrt3 + jit();
      final y = (k - row * 0.5) * spacing + jit();
      out.add([layout[idx], x, y]);
      idx++;
    }
  }
  return out;
}

/// Spots [ballId] on the foot spot or the nearest free point on the long
/// string (towards the foot rail first). Mirrors `spot_ball` exactly.
void spotBall(BallSet balls, int ballId, {TableGeometry? table}) {
  final t = table ?? TableGeometry.standard;
  final fx = t.footSpotX;
  const step = r * 0.125;
  final limit = t.halfLength - r;
  balls.active[ballId] = false;
  var x = fx;
  while (x <= limit) {
    if (!balls.overlapsAny(x, 0.0)) {
      _place(balls, ballId, x);
      return;
    }
    x = x + step;
  }
  x = fx - step;
  while (x >= -limit) {
    if (!balls.overlapsAny(x, 0.0)) {
      _place(balls, ballId, x);
      return;
    }
    x = x - step;
  }
  _place(balls, ballId, fx);
}

void _place(BallSet balls, int id, double x) {
  balls.x[id] = x;
  balls.y[id] = 0.0;
  balls.vx[id] = 0.0;
  balls.vy[id] = 0.0;
  balls.wx[id] = 0.0;
  balls.wy[id] = 0.0;
  balls.wz[id] = 0.0;
  balls.active[id] = true;
}

/// A legal default spot for the cue ball when a player has ball in hand.
(double, double) defaultCuePosition(BallSet balls, {TableGeometry? table, bool kitchen = true}) {
  final t = table ?? TableGeometry.standard;
  final hx = t.headSpotX;
  const hy = 0.0;
  if (!balls.overlapsAny(hx, hy, ignore: cueBall)) return (hx, hy);
  const step = r;
  for (var ring = 1; ring < 40; ring++) {
    for (var a = -ring; a <= ring; a++) {
      for (final b in [-ring, ring]) {
        for (final p in [(hx + a * step, hy + b * step), (hx + b * step, hy + a * step)]) {
          if (kitchen && p.$1 > t.headStringX) continue;
          if (!t.isInsidePlayArea(p.$1, p.$2)) continue;
          if (!balls.overlapsAny(p.$1, p.$2, ignore: cueBall)) return p;
        }
      }
    }
  }
  return (hx, hy);
}

/// The fresh table for a new game: rack plus the cue ball on the head spot.
BallSet newRack(math.Random rng, {TableGeometry? table}) {
  final t = table ?? TableGeometry.standard;
  final bs = BallSet.fromPositions(rackPositions(rng, table: t));
  bs.x[cueBall] = t.headSpotX;
  bs.y[cueBall] = 0.0;
  bs.active[cueBall] = true;
  return bs;
}
