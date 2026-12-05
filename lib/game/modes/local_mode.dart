import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../engine/engine.dart';
import '../game_controller.dart';
import '../game_models.dart';

/// Plans the computer's shot on a background isolate. Top-level so the
/// closure captures nothing but the request.
Future<ShotParams> planShotInBackground(AiRequest req) {
  if (kIsWeb) return Future.value(planShot(req));
  return Isolate.run(() => planShot(req));
}

/// Offline games: against the computer, pass & play, or free practice.
/// Same physics and rules as online; this device is the referee.
class LocalMode {
  LocalMode(this.c, {this.level, int? seed}) : rng = math.Random(seed);

  final GameController c;
  final AiLevel? level;
  final math.Random rng;
  static const aiSeat = 1;
  bool _disposed = false;

  GameKind get kind => c.kind;

  void start() {
    c.onShoot = _onShoot;
    final breaker = kind == GameKind.vsAi ? rng.nextInt(2) : 0;
    c.setPosition(newRack(rng, table: c.table), RulesState(current: breaker), freshRack: true);
    c.beginTurn();
    final who = c.nameOf(breaker);
    c.showBanner(
      kind == GameKind.practice
          ? GameBanner('Practice', sub: 'No opponent, no fouls. Just play.')
          : GameBanner(who == 'You' ? 'You break' : '$who breaks', sub: 'Place the cue ball behind the line'),
    );
    _maybeAi();
  }

  void restart() {
    c.result = null;
    start();
  }

  void rerack() {
    c.setPosition(newRack(rng, table: c.table), RulesState(current: 0), freshRack: true);
    c.beginTurn();
  }

  void _onShoot(ShotParams shot) {
    final seat = c.rules.current;
    final start = c.balls.copy();
    if (shot.cueX != null && shot.cueY != null) {
      start.x[cueBall] = shot.cueX!;
      start.y[cueBall] = shot.cueY!;
      start.active[cueBall] = true;
    }
    final before = start.activeIdSet();
    final rulesBefore = c.rules.copy();
    c.playShot(start, shot, c.seats[seat].mods, shooter: seat, onDone: (res) => _resolve(res, shot, before, rulesBefore, seat));
  }

  void _resolve(SimResult res, ShotParams shot, Set<int> before, RulesState rulesBefore, int seat) {
    if (_disposed) return;
    var after = res.balls.copy();
    if (kind == GameKind.practice) {
      _resolvePractice(after, res);
      return;
    }
    final (next, out) = evaluateShot(rulesBefore, before, res.events, after, calledPocket: shot.calledPocket, table: c.table);
    var fresh = false;
    if (out.rerack) {
      after = newRack(rng, table: c.table);
      fresh = true;
    }
    c.setPosition(after, next, freshRack: fresh);
    if (next.isOver) {
      c.finish(
        GameResult(winner: next.winner!, reason: next.endReason ?? '', youWon: kind == GameKind.passAndPlay ? null : next.winner == 0),
      );
      return;
    }
    c.announce(out, next, seat);
    c.beginTurn();
    _maybeAi();
  }

  void _resolvePractice(BallSet after, SimResult res) {
    final ev = summarize(res.events);
    final r = c.rules.copy()
      ..phase = Phase.play
      ..current = 0
      ..ballInHand = ev.cuePocketed
      ..kitchenOnly = false
      ..shotNumber += 1;
    c.setPosition(after, r);
    final left = after.activeIds().where((i) => i != cueBall).length;
    if (left == 0) {
      c.showBanner(GameBanner('Table cleared!', sub: 'Re-racking...', tone: BannerTone.good));
      Timer(const Duration(milliseconds: 1600), () {
        if (!_disposed) rerack();
      });
    } else if (ev.cuePocketed) {
      c.showBanner(GameBanner('Scratch', sub: 'Ball in hand', tone: BannerTone.bad));
    }
    c.beginTurn();
  }

  Future<void> _maybeAi() async {
    if (kind != GameKind.vsAi || c.rules.isOver || c.rules.current != aiSeat) return;
    final gen = c.turnGen;
    final req = AiRequest(
      balls: c.balls.copy(),
      rules: c.rules.copy(),
      seat: aiSeat,
      level: level ?? AiLevel.hustler,
      seed: rng.nextInt(1 << 31),
      mods: c.seats[aiSeat].mods,
    );
    final started = DateTime.now();
    ShotParams shot;
    try {
      shot = await planShotInBackground(req);
    } catch (_) {
      shot = planShot(req);
    }
    final wait = 700 - DateTime.now().difference(started).inMilliseconds;
    if (wait > 0) await Future<void>.delayed(Duration(milliseconds: wait));
    if (_disposed || gen != c.turnGen) return;
    final ok = await c.scriptAim(shot, gen: gen);
    if (!ok || _disposed) return;
    _onShoot(shot);
  }

  void resign() {
    if (c.rules.isOver) return;
    final loser = kind == GameKind.passAndPlay ? c.rules.current : 0;
    final next = applyForfeit(c.rules, loser);
    c.rules = next;
    c.finish(GameResult(winner: next.winner!, reason: EndReason.forfeit, youWon: kind == GameKind.passAndPlay ? null : false));
  }

  void dispose() {
    _disposed = true;
  }
}
