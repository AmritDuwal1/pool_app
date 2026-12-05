import 'dart:math' as math;

import 'aim.dart';
import 'ball_set.dart';
import 'constants.dart';
import 'rack.dart';
import 'rules.dart';
import 'shot.dart';
import 'simulator.dart';
import 'table_geometry.dart';

/// The computer opponent.
///
/// 1. Enumerate cue position x target x pocket candidates geometrically
///    (clear paths, makeable cut angles), best first.
/// 2. Simulate the most promising ones with the real physics + rules at a
///    few speeds and spins, scoring pots, fouls and the leave.
/// 3. Re-check the best few against the level's own aim and power error
///    (Hustler and Shark), so a shot that a small miss turns into a foul or
///    a lost game loses out to a safer one.
/// 4. Add human-like aim and power error according to the level.
///
/// [planShot] is pure and synchronous; call it through `Isolate.run`.
class AiLevel {
  const AiLevel(this.name, this.aimErrorDeg, this.powerError, this.searchWidth, this.positionPlay, this.robustCheck);

  final String name;
  final double aimErrorDeg;
  final double powerError;
  final int searchWidth;
  final bool positionPlay;

  /// How many of the best shots to re-check against this level's own error
  /// (0: take the best shot as if it would be played perfectly).
  final int robustCheck;

  static const rookie = AiLevel('Rookie', 2.0, 0.12, 4, false, 0);
  static const hustler = AiLevel('Hustler', 0.8, 0.06, 8, true, 8);
  static const shark = AiLevel('Shark', 0.22, 0.03, 14, true, 12);
  static const all = [rookie, hustler, shark];
}

class AiRequest {
  AiRequest({
    required this.balls,
    required this.rules,
    required this.seat,
    required this.level,
    required this.seed,
    this.mods = const CueModifiers(),
  });

  final BallSet balls;
  final RulesState rules;
  final int seat;
  final AiLevel level;
  final int seed;
  final CueModifiers mods;
}

class _Candidate {
  _Candidate(this.cueX, this.cueY, this.target, this.pocket, this.dirX, this.dirY, this.distance, this.ease);
  final double cueX, cueY;
  final int target;
  final int pocket;
  final double dirX, dirY;
  final double distance;
  final double ease;
}

ShotParams planShot(AiRequest req) {
  final rng = math.Random(req.seed);
  final table = TableGeometry.standard;
  final rules = req.rules;
  final balls = req.balls;

  if (rules.phase == Phase.breakShot) {
    final y = (rng.nextDouble() - 0.5) * 0.12;
    final shot = ShotParams(
      dirX: table.footSpotX - table.headSpotX,
      dirY: -y + (rng.nextDouble() - 0.5) * 0.004,
      power: 0.92 + rng.nextDouble() * 0.08,
      cueX: rules.ballInHand ? table.headSpotX : null,
      cueY: rules.ballInHand ? y : null,
    );
    return shot.quantized();
  }

  final active = balls.activeIdSet();
  final targets = legalTargets(rules, req.seat, active).where(active.contains).toList();
  final onEight = targets.length == 1 && targets.first == eightBall;

  final cueSpots = <(double, double)>[];
  if (rules.ballInHand) {
    cueSpots.addAll(_ballInHandSpots(balls, targets, rules.kitchenOnly, table));
    if (cueSpots.isEmpty || !balls.active[cueBall]) {
      final (x, y) = defaultCuePosition(balls, table: table, kitchen: rules.kitchenOnly);
      cueSpots.add((x, y));
    }
    if (balls.active[cueBall]) cueSpots.add((balls.x[cueBall], balls.y[cueBall]));
  } else {
    cueSpots.add((balls.x[cueBall], balls.y[cueBall]));
  }

  final candidates = <_Candidate>[];
  for (final (cx, cy) in cueSpots) {
    for (final tgt in targets) {
      candidates.addAll(_potCandidates(balls, cx, cy, tgt, table));
    }
  }
  candidates.sort((a, b) => b.ease.compareTo(a.ease));

  final scored = <(ShotParams, double)>[];
  final spins = req.level.positionPlay ? const [(0.0, 0.0), (0.0, 0.55), (0.0, -0.6)] : const [(0.0, 0.0)];

  for (final c in candidates.take(req.level.searchWidth)) {
    final base = (0.16 + 0.2 * c.distance).clamp(0.12, 0.85);
    for (final pw in [base * 0.8, base, base * 1.3]) {
      for (final (sx, sy) in spins) {
        final shot = ShotParams(
          dirX: c.dirX,
          dirY: c.dirY,
          power: pw.clamp(0.05, 1.0),
          spinX: sx,
          spinY: sy,
          cueX: rules.ballInHand ? c.cueX : null,
          cueY: rules.ballInHand ? c.cueY : null,
          calledPocket: onEight ? c.pocket : null,
        ).quantized();
        final bonus = c.ease * 20 + rng.nextDouble() * 5;
        scored.add((shot, _score(req, shot, active) + bonus));
      }
    }
  }

  // No pot keeps the table: consider playing safe as well.
  if (scored.every((e) => e.$2 < 0)) {
    scored.addAll(_safeties(req, targets, cueSpots.first, rng, onEight));
  }
  scored.sort((a, b) => b.$2.compareTo(a.$2));

  var best = scored.isEmpty ? ShotParams(dirX: 1, dirY: 0, power: 0.3, cueX: cueSpots.first.$1, cueY: cueSpots.first.$2) : scored.first.$1;
  if (req.level.robustCheck > 0 && scored.length > 1) {
    var bestExpected = -double.infinity;
    for (final (shot, score) in scored.take(req.level.robustCheck)) {
      final expected = _expectedScore(req, shot, score, active);
      if (expected > bestExpected) {
        bestExpected = expected;
        best = shot;
      }
    }
  }

  // Human error.
  return _perturb(best, _gauss(rng) * req.level.aimErrorDeg * math.pi / 180, _gauss(rng) * req.level.powerError);
}

/// [shot] turned by [angle] radians, with its power scaled by 1 + [power].
ShotParams _perturb(ShotParams shot, double angle, double power) {
  final ca = math.cos(angle), sa = math.sin(angle);
  return ShotParams(
    dirX: shot.dirX * ca - shot.dirY * sa,
    dirY: shot.dirX * sa + shot.dirY * ca,
    power: (shot.power * (1 + power)).clamp(0.05, 1.0),
    spinX: shot.spinX,
    spinY: shot.spinY,
    cueX: shot.cueX,
    cueY: shot.cueY,
    calledPocket: shot.calledPocket,
  ).quantized();
}

/// The score [shot] can expect when played with the level's aim and power
/// error: a three-point Gauss-Hermite rule on each error separately (nodes
/// at 0 and +-sqrt(3) sigma, weights 2/3 and 1/6), treating the two errors
/// as additive. [exact] is the error-free score, already computed.
double _expectedScore(AiRequest req, ShotParams shot, double exact, Set<int> active) {
  const k = 1.7320508075688772;
  final aim = req.level.aimErrorDeg * math.pi / 180 * k;
  final power = req.level.powerError * k;
  var sum = 0.0;
  for (final (a, p) in [(aim, 0.0), (-aim, 0.0), (0.0, power), (0.0, -power)]) {
    sum += _score(req, _perturb(shot, a, p), active);
  }
  return exact / 3 + sum / 6;
}

Iterable<_Candidate> _potCandidates(BallSet balls, double cx, double cy, int tgt, TableGeometry table) sync* {
  final tx = balls.x[tgt], ty = balls.y[tgt];
  for (var k = 0; k < table.pockets.length; k++) {
    final p = table.pockets[k];
    // Two aim points per pocket: the mouth centre suits straight approaches,
    // the drop point suits angled ones. Simulation picks whichever drops.
    for (final (px, py) in [(p.mouthX, p.mouthY), (p.x, p.y)]) {
      var ux = px - tx, uy = py - ty;
      final d2 = math.sqrt(ux * ux + uy * uy);
      if (d2 < 1e-6) continue;
      ux /= d2;
      uy /= d2;
      if (p.isSide && uy.abs() < 0.4) continue; // too shallow for a side pocket
      final gx = tx - ux * twoR, gy = ty - uy * twoR;
      var ax = gx - cx, ay = gy - cy;
      final d1 = math.sqrt(ax * ax + ay * ay);
      if (d1 < 1e-6) continue;
      ax /= d1;
      ay /= d1;
      final cosCut = ax * ux + ay * uy;
      if (cosCut < 0.2) continue; // cut steeper than ~78 degrees
      if (!pathClear(balls, tx, ty, p.mouthX, p.mouthY, {tgt, cueBall})) continue;
      if (!pathClear(balls, cx, cy, gx, gy, {tgt, cueBall})) continue;
      final ease = cosCut * cosCut / (1 + 1.2 * d1 + 1.8 * d2);
      yield _Candidate(cx, cy, tgt, k, ax, ay, d1 + d2, ease);
    }
  }
}

double _score(AiRequest req, ShotParams shot, Set<int> active) {
  final balls = req.balls.copy();
  if (shot.cueX != null) {
    balls.x[cueBall] = shot.cueX!;
    balls.y[cueBall] = shot.cueY!;
    balls.active[cueBall] = true;
  }
  if (!balls.active[cueBall]) return -1e9;
  final res = runShot(balls, shot, powerMult: req.mods.powerMult, tipOffset: req.mods.tipOffset);
  final after = res.balls.copy();
  final (next, out) = evaluateShot(req.rules, active, res.events, after, calledPocket: shot.calledPocket);
  if (next.isOver) return next.winner == req.seat ? 1e6 : -1e6;
  if (out.foul != null) return -500.0 - (out.cuePocketed ? 100 : 0);
  if (out.continues) {
    return 1000.0 + 60.0 * _openShots(after, next, req.seat) + 25.0 * out.pocketed.length;
  }
  return -100.0 - 40.0 * _openShots(after, next, 1 - req.seat);
}

/// Number of simple pots available to [seat] from the current table.
int _openShots(BallSet balls, RulesState rules, int seat) {
  if (!balls.active[cueBall]) return 0;
  final active = balls.activeIdSet();
  final table = TableGeometry.standard;
  var n = 0;
  for (final tgt in legalTargets(rules, seat, active)) {
    if (!active.contains(tgt)) continue;
    n += _potCandidates(balls, balls.x[cueBall], balls.y[cueBall], tgt, table).where((c) => c.ease > 0.05).length;
  }
  return math.min(n, 6);
}

Iterable<(double, double)> _ballInHandSpots(BallSet balls, List<int> targets, bool kitchen, TableGeometry table) sync* {
  var count = 0;
  for (final tgt in targets) {
    final tx = balls.x[tgt], ty = balls.y[tgt];
    for (final p in table.pockets) {
      var ux = p.mouthX - tx, uy = p.mouthY - ty;
      final d = math.sqrt(ux * ux + uy * uy);
      ux /= d;
      uy /= d;
      if (p.isSide && uy.abs() < 0.4) continue;
      if (!pathClear(balls, tx, ty, p.mouthX, p.mouthY, {tgt, cueBall})) continue;
      for (final back in const [0.22, 0.4]) {
        final x = tx - ux * (twoR + back), y = ty - uy * (twoR + back);
        if (kitchen && x > table.headStringX) continue;
        if (!table.isInsidePlayArea(x, y)) continue;
        if (balls.overlapsAny(x, y, ignore: cueBall, slack: -1e-4)) continue;
        yield (x, y);
        if (++count >= 8) return;
      }
    }
  }
}

/// Gentle shots that just touch a legal ball, scored like any other shot:
/// the best leave the opponent the fewest open pots.
List<(ShotParams, double)> _safeties(AiRequest req, List<int> targets, (double, double) cue, math.Random rng, bool onEight) {
  final out = <(ShotParams, double)>[];
  final balls = req.balls;
  final active = balls.activeIdSet();
  for (final tgt in targets) {
    final baseX = balls.x[tgt] - cue.$1, baseY = balls.y[tgt] - cue.$2;
    for (var k = 0; k < 4; k++) {
      final off = (rng.nextDouble() - 0.5) * 0.6;
      final c = math.cos(off * 0.3), s = math.sin(off * 0.3);
      final shot = ShotParams(
        dirX: baseX * c - baseY * s,
        dirY: baseX * s + baseY * c,
        power: 0.25 + rng.nextDouble() * 0.3,
        cueX: req.rules.ballInHand ? cue.$1 : null,
        cueY: req.rules.ballInHand ? cue.$2 : null,
        calledPocket: onEight ? 0 : null,
      ).quantized();
      out.add((shot, _score(req, shot, active)));
    }
  }
  return out;
}

double _gauss(math.Random rng) {
  final u1 = math.max(1e-12, rng.nextDouble());
  final u2 = rng.nextDouble();
  return math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2);
}
