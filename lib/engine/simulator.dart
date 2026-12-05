import 'dart:math' as math;
import 'dart:typed_data';

import 'ball_set.dart';
import 'constants.dart';
import 'shot.dart';
import 'table_geometry.dart';

/// Deterministic pool physics, mirrored line-for-line from
/// `backend/game_engine/physics.py`. Any change here must be made there too
/// (and the shared test vectors regenerated); the server re-simulates every
/// online shot with the Python twin and both must agree bit-for-bit.

enum SimEventKind { hit, rail, pocket }

class SimEvent {
  const SimEvent(this.kind, this.t, this.a, this.b, this.speed);

  final SimEventKind kind;
  final double t;

  /// hit: lower ball id. rail / pocket: the ball.
  final int a;

  /// hit: higher ball id. pocket: pocket index. rail: -1.
  final int b;

  /// Impact speed (hit / rail), 0 for pockets.
  final double speed;

  List<Object> toJson() => switch (kind) {
    SimEventKind.hit => ['hit', t, a, b, speed],
    SimEventKind.rail => ['rail', t, a, speed],
    SimEventKind.pocket => ['pocket', t, a, b],
  };

  factory SimEvent.fromJson(List<dynamic> j) {
    final t = (j[1] as num).toDouble();
    switch (j[0] as String) {
      case 'hit':
        return SimEvent(SimEventKind.hit, t, (j[2] as num).toInt(), (j[3] as num).toInt(), (j[4] as num).toDouble());
      case 'rail':
        return SimEvent(SimEventKind.rail, t, (j[2] as num).toInt(), -1, (j[3] as num).toDouble());
      default:
        return SimEvent(SimEventKind.pocket, t, (j[2] as num).toInt(), (j[3] as num).toInt(), 0.0);
    }
  }
}

class SimResult {
  SimResult(this.balls, this.events, this.steps, this.frames, this.masks);

  final BallSet balls;
  final List<SimEvent> events;
  final int steps;

  /// Ball positions after every step: `(steps + 1) * numBalls * 2` floats,
  /// frame 0 being the position at the moment of the strike.
  final Float32List? frames;

  /// Bitmask of balls still on the table at each frame.
  final Int32List? masks;

  double get duration => steps * dt;
}

/// Apply the cue impulse to the cue ball (level cue, no squirt).
void strike(BallSet balls, ShotParams shot, {double powerMult = 1.0, double tipOffset = baseTipOffset}) {
  final dx = shot.dirX;
  final dy = shot.dirY;
  final length = math.sqrt(dx * dx + dy * dy);
  final ex = dx / length;
  final ey = dy / length;
  final speed = minShotSpeed + (maxShotSpeed * powerMult - minShotSpeed) * shot.power;
  var sx = shot.spinX;
  var sy = shot.spinY;
  final s2 = sx * sx + sy * sy;
  if (s2 > 1.0) {
    final s = math.sqrt(s2);
    sx = sx / s;
    sy = sy / s;
  }
  final a = sx * tipOffset * r;
  final b = sy * tipOffset * r;
  final k = 2.5 * speed / r2;
  balls.vx[0] = speed * ex;
  balls.vy[0] = speed * ey;
  balls.wx[0] = -k * b * ey;
  balls.wy[0] = k * b * ex;
  balls.wz[0] = k * a;
}

double _cushionImpulse(BallSet bs, int i, double nx, double ny) {
  final vxi = bs.vx[i];
  final vyi = bs.vy[i];
  final vn = vxi * nx + vyi * ny;
  if (vn >= 0.0) return 0.0;
  final tx = -ny;
  final ty = nx;
  final vt = vxi * tx + vyi * ty;
  final jn = onePlusEc * (-vn);
  final s = vt - r * bs.wz[i];
  var jt = -twoSevenths * s;
  final jmax = muCushion * jn;
  if (jt > jmax) {
    jt = jmax;
  } else if (jt < -jmax) {
    jt = -jmax;
  }
  bs.vx[i] = vxi + jn * nx + jt * tx;
  bs.vy[i] = vyi + jn * ny + jt * ty;
  bs.wz[i] = bs.wz[i] - spinK * jt;
  final k = cushionSpinK * jn;
  bs.wx[i] = bs.wx[i] + k * tx;
  bs.wy[i] = bs.wy[i] + k * ty;
  return -vn;
}

double _ballImpulse(BallSet bs, int i, int j) {
  final dx = bs.x[j] - bs.x[i];
  final dy = bs.y[j] - bs.y[i];
  final d = math.sqrt(dx * dx + dy * dy);
  double nx, ny;
  if (d == 0.0) {
    nx = 1.0;
    ny = 0.0;
  } else {
    nx = dx / d;
    ny = dy / d;
  }
  final vrel = (bs.vx[i] - bs.vx[j]) * nx + (bs.vy[i] - bs.vy[j]) * ny;
  if (vrel <= 0.0) return 0.0;
  final jn = halfOnePlusEb * vrel;
  bs.vx[i] = bs.vx[i] - jn * nx;
  bs.vy[i] = bs.vy[i] - jn * ny;
  bs.vx[j] = bs.vx[j] + jn * nx;
  bs.vy[j] = bs.vy[j] + jn * ny;
  return vrel;
}

void _applyFriction(BallSet bs, int i) {
  var vxi = bs.vx[i];
  var vyi = bs.vy[i];
  var wxi = bs.wx[i];
  var wyi = bs.wy[i];
  if (vxi == 0.0 && vyi == 0.0 && wxi == 0.0 && wyi == 0.0) {
    bs.wz[i] = 0.0;
    return;
  }
  final ux = vxi - r * wyi;
  final uy = vyi + r * wxi;
  final u = math.sqrt(ux * ux + uy * uy);
  if (u > uEps) {
    if (slideDu >= u) {
      vxi = vxi - twoSevenths * ux;
      vyi = vyi - twoSevenths * uy;
      wxi = -vyi / r;
      wyi = vxi / r;
    } else {
      final a = slideDv / u;
      vxi = vxi - a * ux;
      vyi = vyi - a * uy;
      final k = spinK * a;
      wxi = wxi - k * uy;
      wyi = wyi + k * ux;
    }
  } else {
    final speed = math.sqrt(vxi * vxi + vyi * vyi);
    final dec = rollDv + rollDragDt * speed;
    if (speed <= dec || speed < vStop) {
      vxi = 0.0;
      vyi = 0.0;
      wxi = 0.0;
      wyi = 0.0;
    } else {
      final f = (speed - dec) / speed;
      vxi = vxi * f;
      vyi = vyi * f;
      wxi = -vyi / r;
      wyi = vxi / r;
    }
  }
  var wzi = bs.wz[i];
  if (vxi == 0.0 && vyi == 0.0 && wxi == 0.0 && wyi == 0.0) {
    wzi = 0.0;
  } else if (wzi > spinDw) {
    wzi = wzi - spinDw;
  } else if (wzi < -spinDw) {
    wzi = wzi + spinDw;
  } else {
    wzi = 0.0;
  }
  bs.vx[i] = vxi;
  bs.vy[i] = vyi;
  bs.wx[i] = wxi;
  bs.wy[i] = wyi;
  bs.wz[i] = wzi;
}

bool _anyMoving(BallSet bs) {
  for (var i = 0; i < numBalls; i++) {
    if (bs.active[i] && (bs.vx[i] != 0.0 || bs.vy[i] != 0.0 || bs.wx[i] != 0.0 || bs.wy[i] != 0.0)) {
      return true;
    }
  }
  return false;
}

void _advance(BallSet bs, double t) {
  final x = bs.x, y = bs.y, vx = bs.vx, vy = bs.vy, active = bs.active;
  for (var i = 0; i < numBalls; i++) {
    if (active[i]) {
      x[i] = x[i] + vx[i] * t;
      y[i] = y[i] + vy[i] * t;
    }
  }
}

void _step(BallSet bs, TableGeometry table, int stepIndex, List<SimEvent> events) {
  final x = bs.x, y = bs.y, vx = bs.vx, vy = bs.vy, active = bs.active;
  final segAx = table.segAx, segAy = table.segAy, segNx = table.segNx, segNy = table.segNy;
  final segUx = table.segUx, segUy = table.segUy, segLen = table.segLen;
  final nSeg = segAx.length;
  final tipX = table.tipX, tipY = table.tipY;
  final nTip = tipX.length;
  final pocketX = table.pocketX, pocketY = table.pocketY, pocketR = table.pocketR;
  final nPocket = pocketX.length;
  final safeX = table.safeX;
  final safeY = table.safeY;
  final stepStart = stepIndex * dt;
  var remaining = dt;
  var elapsed = 0.0;
  var count = 0;
  const n = numBalls;

  while (true) {
    var bestT = remaining;
    var kind = 0;
    var bi = -1;
    var bj = -1;

    // Ball <-> ball
    for (var i = 0; i < n; i++) {
      if (!active[i]) continue;
      final xi = x[i];
      final yi = y[i];
      final vxi = vx[i];
      final vyi = vy[i];
      final mi = vxi != 0.0 || vyi != 0.0;
      for (var j = i + 1; j < n; j++) {
        if (!active[j]) continue;
        final vxj = vx[j];
        final vyj = vy[j];
        if (!mi && vxj == 0.0 && vyj == 0.0) continue;
        final dvx = vxj - vxi;
        final dvy = vyj - vyi;
        final dx = x[j] - xi;
        final dy = y[j] - yi;
        if (dx.abs() - dvx.abs() * bestT > twoR) continue;
        if (dy.abs() - dvy.abs() * bestT > twoR) continue;
        final b = dx * dvx + dy * dvy;
        if (b >= 0.0) continue;
        final c = dx * dx + dy * dy - fourR2;
        double t;
        if (c <= 0.0) {
          t = 0.0;
        } else {
          final a = dvx * dvx + dvy * dvy;
          final disc = b * b - a * c;
          if (disc <= 0.0) continue;
          t = c / (-b + math.sqrt(disc));
        }
        if (t < bestT) {
          bestT = t;
          kind = 1;
          bi = i;
          bj = j;
        }
      }
    }

    // Ball <-> cushions, jaw tips and pockets
    for (var i = 0; i < n; i++) {
      if (!active[i]) continue;
      final vxi = vx[i];
      final vyi = vy[i];
      if (vxi == 0.0 && vyi == 0.0) continue;
      final xi = x[i];
      final yi = y[i];
      final ex = xi + vxi * bestT;
      final ey = yi + vyi * bestT;
      if (xi.abs() < safeX && ex.abs() < safeX && yi.abs() < safeY && ey.abs() < safeY) continue;
      for (var s = 0; s < nSeg; s++) {
        final snx = segNx[s];
        final sny = segNy[s];
        final vn = vxi * snx + vyi * sny;
        if (vn >= 0.0) continue;
        final dist = (xi - segAx[s]) * snx + (yi - segAy[s]) * sny - r;
        if (dist < -r) continue;
        double t;
        if (dist <= 0.0) {
          t = 0.0;
        } else {
          t = dist / (-vn);
        }
        if (t >= bestT) continue;
        final px = xi + vxi * t - segAx[s];
        final py = yi + vyi * t - segAy[s];
        final proj = px * segUx[s] + py * segUy[s];
        if (proj < 0.0 || proj > segLen[s]) continue;
        bestT = t;
        kind = 2;
        bi = i;
        bj = s;
      }
      final a = vxi * vxi + vyi * vyi;
      for (var k = 0; k < nTip; k++) {
        final dx = xi - tipX[k];
        final dy = yi - tipY[k];
        final b = dx * vxi + dy * vyi;
        if (b >= 0.0) continue;
        final c = dx * dx + dy * dy - r2;
        double t;
        if (c <= 0.0) {
          t = 0.0;
        } else {
          final disc = b * b - a * c;
          if (disc <= 0.0) continue;
          t = c / (-b + math.sqrt(disc));
        }
        if (t < bestT) {
          bestT = t;
          kind = 3;
          bi = i;
          bj = k;
        }
      }
      for (var k = 0; k < nPocket; k++) {
        final dx = xi - pocketX[k];
        final dy = yi - pocketY[k];
        final pr = pocketR[k];
        final c = dx * dx + dy * dy - pr * pr;
        double t;
        if (c <= 0.0) {
          t = 0.0;
        } else {
          final b = dx * vxi + dy * vyi;
          if (b >= 0.0) continue;
          final disc = b * b - a * c;
          if (disc <= 0.0) continue;
          t = c / (-b + math.sqrt(disc));
        }
        if (t < bestT) {
          bestT = t;
          kind = 4;
          bi = i;
          bj = k;
        }
      }
    }

    if (kind == 0) {
      _advance(bs, remaining);
      break;
    }
    _advance(bs, bestT);
    elapsed = elapsed + bestT;
    remaining = remaining - bestT;
    final te = stepStart + elapsed;
    if (kind == 1) {
      final speed = _ballImpulse(bs, bi, bj);
      events.add(SimEvent(SimEventKind.hit, te, bi, bj, speed));
    } else if (kind == 2) {
      final speed = _cushionImpulse(bs, bi, segNx[bj], segNy[bj]);
      events.add(SimEvent(SimEventKind.rail, te, bi, -1, speed));
    } else if (kind == 3) {
      final dx = x[bi] - tipX[bj];
      final dy = y[bi] - tipY[bj];
      final d = math.sqrt(dx * dx + dy * dy);
      double nx, ny;
      if (d == 0.0) {
        nx = 1.0;
        ny = 0.0;
      } else {
        nx = dx / d;
        ny = dy / d;
      }
      final speed = _cushionImpulse(bs, bi, nx, ny);
      events.add(SimEvent(SimEventKind.rail, te, bi, -1, speed));
    } else {
      active[bi] = false;
      vx[bi] = 0.0;
      vy[bi] = 0.0;
      bs.wx[bi] = 0.0;
      bs.wy[bi] = 0.0;
      bs.wz[bi] = 0.0;
      events.add(SimEvent(SimEventKind.pocket, te, bi, bj, 0.0));
    }
    count += 1;
    if (count >= maxEventsPerStep) {
      _advance(bs, remaining);
      break;
    }
  }

  for (var i = 0; i < n; i++) {
    if (active[i]) _applyFriction(bs, i);
  }
}

/// Runs the balls until everything stops; [balls] is modified in place.
/// With [record], every step's positions are kept for animation playback.
SimResult simulate(BallSet balls, {TableGeometry? table, double maxTime = maxSimTime, bool record = false}) {
  final tbl = table ?? TableGeometry.standard;
  final events = <SimEvent>[];
  var steps = 0;
  final maxSteps = (maxTime / dt).toInt();
  final frameList = record ? <Float32List>[] : null;
  final maskList = record ? <int>[] : null;

  void capture() {
    final f = Float32List(numBalls * 2);
    var mask = 0;
    for (var i = 0; i < numBalls; i++) {
      f[i * 2] = balls.x[i];
      f[i * 2 + 1] = balls.y[i];
      if (balls.active[i]) mask |= 1 << i;
    }
    frameList!.add(f);
    maskList!.add(mask);
  }

  if (record) capture();
  while (_anyMoving(balls)) {
    if (steps >= maxSteps) {
      balls.stopAll();
      break;
    }
    _step(balls, tbl, steps, events);
    steps += 1;
    if (record) capture();
  }

  Float32List? frames;
  Int32List? masks;
  if (record) {
    frames = Float32List(frameList!.length * numBalls * 2);
    for (var i = 0; i < frameList.length; i++) {
      frames.setRange(i * numBalls * 2, (i + 1) * numBalls * 2, frameList[i]);
    }
    masks = Int32List.fromList(maskList!);
  }
  return SimResult(balls, events, steps, frames, masks);
}

/// Places the balls, strikes the cue ball and simulates the whole shot.
SimResult runShot(
  BallSet start,
  ShotParams shot, {
  TableGeometry? table,
  double powerMult = 1.0,
  double tipOffset = baseTipOffset,
  bool record = false,
}) {
  final bs = start.copy();
  bs.stopAll();
  if (shot.cueX != null && shot.cueY != null) {
    bs.x[0] = shot.cueX!;
    bs.y[0] = shot.cueY!;
    bs.active[0] = true;
  }
  strike(bs, shot, powerMult: powerMult, tipOffset: tipOffset);
  return simulate(bs, table: table, record: record);
}
