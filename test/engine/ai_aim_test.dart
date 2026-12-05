import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:velvet_break/engine/engine.dart';

void main() {
  final table = TableGeometry.standard;

  test('aim prediction finds the ghost ball and object direction', () {
    final balls = BallSet.fromPositions([
      [0, -0.4, 0.0],
      [3, 0.2, 0.0],
    ]);
    final p = predictAim(balls, 1, 0);
    expect(p.hitBall, 3);
    expect(p.ghostX, closeTo(0.2 - twoR, 1e-9));
    expect(p.objDirX, closeTo(1, 1e-9));
    expect(p.cueDirX, isNull); // full hit: no deflection
  });

  test('aim prediction reflects off a cushion', () {
    final balls = BallSet.fromPositions([
      [0, 0.0, 0.0],
    ]);
    final p = predictAim(balls, 0.3, 1, bounces: 1);
    expect(p.path.length, 3);
    expect(p.path[1].$2, closeTo(table.halfWidth - r, 1e-9));
  });

  test('pathClear detects blockers', () {
    final balls = BallSet.fromPositions([
      [0, -0.4, 0.0],
      [1, 0.0, 0.01],
    ]);
    expect(pathClear(balls, -0.4, 0, 0.4, 0, {0}), isFalse);
    expect(pathClear(balls, -0.4, 0.2, 0.4, 0.2, {0}), isTrue);
  });

  test('shark AI pots an easy ball and keeps the table', () {
    var potted = 0;
    for (var seed = 0; seed < 10; seed++) {
      final rng = math.Random(seed);
      final balls = BallSet.fromPositions([
        [0, -0.3 + rng.nextDouble() * 0.1, -0.1 + rng.nextDouble() * 0.2],
        [2, 0.55, 0.25],
        [10, -0.6, -0.3],
        [8, 0.0, -0.3],
      ]);
      final rules = RulesState(phase: Phase.play, groups: [Group.solids, Group.stripes], ballInHand: false, kitchenOnly: false);
      final shot = planShot(AiRequest(balls: balls, rules: rules, seat: 0, level: AiLevel.shark, seed: seed));
      final res = runShot(balls, shot);
      final (next, out) = evaluateShot(rules, balls.activeIdSet(), res.events, res.balls.copy(), calledPocket: shot.calledPocket);
      if (out.pocketed.contains(2) && out.foul == null && next.current == 0) potted++;
    }
    expect(potted, greaterThanOrEqualTo(7));
  });

  test('AI calls a pocket and plays the 8 when on it', () {
    final balls = BallSet.fromPositions([
      [0, -0.2, 0.0],
      [8, 0.5, 0.2],
      [12, -0.6, -0.3],
    ]);
    final rules = RulesState(phase: Phase.play, groups: [Group.solids, Group.stripes], ballInHand: false, kitchenOnly: false);
    final shot = planShot(AiRequest(balls: balls, rules: rules, seat: 0, level: AiLevel.shark, seed: 1));
    expect(shot.calledPocket, isNotNull);
  });

  test('AI with ball in hand places the cue ball legally', () {
    final balls = BallSet.fromPositions([
      [5, 0.3, 0.1],
      [13, -0.2, -0.2],
      [8, 0.6, -0.3],
    ]);
    final rules = RulesState(phase: Phase.play, groups: [Group.solids, Group.stripes], ballInHand: true, kitchenOnly: false);
    final shot = planShot(AiRequest(balls: balls, rules: rules, seat: 0, level: AiLevel.hustler, seed: 3));
    expect(shot.cueX, isNotNull);
    expect(validateCuePlacement(balls, shot.cueX!, shot.cueY!, false), isTrue);
  });

  test('AI break comes from the kitchen at high power', () {
    final balls = newRack(math.Random(4));
    final shot = planShot(AiRequest(balls: balls, rules: RulesState(), seat: 0, level: AiLevel.rookie, seed: 2));
    expect(shot.cueX! <= table.headStringX, isTrue);
    expect(shot.power, greaterThan(0.9));
  });

  test('shark games end with a legal 8-ball, not a blunder', () {
    // Shark plays both sides from a real rack and break.
    var legal = 0;
    const games = 12;
    for (var g = 0; g < games; g++) {
      final rng = math.Random(1000 + g);
      var balls = newRack(rng);
      var rules = RulesState(current: g % 2);
      for (var turn = 0; turn < 120 && !rules.isOver; turn++) {
        final shot = planShot(AiRequest(balls: balls, rules: rules, seat: rules.current, level: AiLevel.shark, seed: g * 1000 + turn));
        final start = balls.copy();
        if (shot.cueX != null) {
          start.x[cueBall] = shot.cueX!;
          start.y[cueBall] = shot.cueY!;
          start.active[cueBall] = true;
        }
        final active = start.activeIdSet();
        final res = runShot(start, shot);
        final after = res.balls.copy(); // the rules may re-spot balls in it
        final (next, out) = evaluateShot(rules, active, res.events, after, calledPocket: shot.calledPocket);
        balls = out.rerack ? newRack(rng) : after;
        rules = next;
      }
      if (rules.endReason == EndReason.eightPotted) legal++;
    }
    expect(legal, greaterThanOrEqualTo(games - 1));
  });
}
