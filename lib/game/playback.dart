import 'dart:typed_data';

import '../engine/engine.dart';

/// Replays a recorded simulation in real time.
///
/// Positions are interpolated between the fixed 1/120 s physics frames, and
/// events are released as playback time passes them (for sounds). Balls that
/// drop get a short "sink" animation towards the pocket centre.
class ShotPlayback {
  ShotPlayback(this.result, this.table)
    : frames = result.frames!,
      masks = result.masks!,
      _sinks = {
        for (final e in result.events)
          if (e.kind == SimEventKind.pocket) e.a: (e.t, e.b),
      };

  final SimResult result;
  final TableGeometry table;
  final Float32List frames;
  final Int32List masks;
  final Map<int, (double, int)> _sinks;

  static const sinkTime = 0.28;

  double t = 0;
  int _nextEvent = 0;

  double get duration => result.duration;
  bool get finished => t >= duration + sinkTime;

  /// Advances the clock and calls [onEvent] for every event passed.
  void advance(double seconds, void Function(SimEvent e) onEvent) {
    t += seconds;
    final events = result.events;
    while (_nextEvent < events.length && events[_nextEvent].t <= t) {
      onEvent(events[_nextEvent]);
      _nextEvent++;
    }
  }

  /// Ball [i] at the current time: (x, y, scale) or null when gone.
  /// scale < 1 while the ball is sinking into a pocket.
  (double, double, double)? ballAt(int i) {
    final steps = result.steps;
    final f = t / dt;
    var f0 = f.floor();
    if (f0 < 0) f0 = 0;
    if (f0 > steps) f0 = steps;
    final f1 = f0 < steps ? f0 + 1 : steps;
    final a = (f - f0).clamp(0.0, 1.0);
    final bit = 1 << i;
    final present = (masks[f1] & bit) != 0;
    if (!present && (masks[0] & bit) == 0) return null;

    final i0 = (f0 * numBalls + i) * 2;
    final i1 = (f1 * numBalls + i) * 2;
    final x = frames[i0] + (frames[i1] - frames[i0]) * a;
    final y = frames[i0 + 1] + (frames[i1 + 1] - frames[i0 + 1]) * a;
    if (present) return (x, y, 1.0);

    final sink = _sinks[i];
    if (sink == null) return null;
    final u = ((t - sink.$1) / sinkTime).clamp(0.0, 1.0);
    if (u >= 1.0) return null;
    final pocket = table.pockets[sink.$2];
    final e = u * u * (3 - 2 * u);
    // Head for the visible hole, a little beyond the capture circle.
    final px = pocket.isSide ? 0.0 : pocket.x.sign * (table.halfLength + 0.012);
    final py = pocket.isSide ? pocket.y.sign * (table.halfWidth + 0.042) : pocket.y.sign * (table.halfWidth + 0.012);
    final ex = frames[i1], ey = frames[i1 + 1];
    return (ex + (px - ex) * e, ey + (py - ey) * e, 1.0 - 0.45 * e);
  }
}
