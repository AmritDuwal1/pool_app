import 'dart:typed_data';

import 'constants.dart';

/// State of all 16 balls, indexed by ball id (0 = cue ball, 8 = eight ball).
/// Mirrors `BallSet` in `backend/game_engine/physics.py`.
class BallSet {
  BallSet()
    : x = Float64List(numBalls),
      y = Float64List(numBalls),
      vx = Float64List(numBalls),
      vy = Float64List(numBalls),
      wx = Float64List(numBalls),
      wy = Float64List(numBalls),
      wz = Float64List(numBalls),
      active = List<bool>.filled(numBalls, false);

  BallSet._(this.x, this.y, this.vx, this.vy, this.wx, this.wy, this.wz, this.active);

  final Float64List x, y, vx, vy, wx, wy, wz;
  final List<bool> active;

  /// Builds a set from `[[id, x, y], ...]` (the wire format).
  factory BallSet.fromPositions(Iterable<List<num>> positions) {
    final bs = BallSet();
    for (final p in positions) {
      final id = p[0].toInt();
      bs.x[id] = p[1].toDouble();
      bs.y[id] = p[2].toDouble();
      bs.active[id] = true;
    }
    return bs;
  }

  factory BallSet.fromJson(List<dynamic> json) => BallSet.fromPositions(json.map((e) => (e as List).cast<num>()));

  List<List<num>> toPositions() => [
    for (var i = 0; i < numBalls; i++)
      if (active[i]) [i, x[i], y[i]],
  ];

  BallSet copy() => BallSet._(
    Float64List.fromList(x),
    Float64List.fromList(y),
    Float64List.fromList(vx),
    Float64List.fromList(vy),
    Float64List.fromList(wx),
    Float64List.fromList(wy),
    Float64List.fromList(wz),
    List<bool>.of(active),
  );

  void stopAll() {
    for (var i = 0; i < numBalls; i++) {
      vx[i] = 0.0;
      vy[i] = 0.0;
      wx[i] = 0.0;
      wy[i] = 0.0;
      wz[i] = 0.0;
    }
  }

  List<int> activeIds() => [
    for (var i = 0; i < numBalls; i++)
      if (active[i]) i,
  ];

  Set<int> activeIdSet() => activeIds().toSet();

  bool overlapsAny(double px, double py, {int ignore = -1, double slack = 0.0}) {
    final limit = fourR2 - slack;
    for (var i = 0; i < numBalls; i++) {
      if (i == ignore || !active[i]) continue;
      final dx = x[i] - px;
      final dy = y[i] - py;
      if (dx * dx + dy * dy < limit) return true;
    }
    return false;
  }

  bool isMoving(int i) => active[i] && (vx[i] != 0.0 || vy[i] != 0.0 || wx[i] != 0.0 || wy[i] != 0.0);
}
