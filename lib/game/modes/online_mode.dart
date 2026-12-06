import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../config.dart';
import '../../engine/engine.dart';
import '../../services/socket.dart';
import '../game_controller.dart';
import '../game_models.dart';

/// A server-refereed match over `/ws/match/<id>/` (see docs/protocol.md).
///
/// Own shots are simulated locally and animated at once; the server re-runs
/// the identical deterministic simulation and its result is applied when the
/// animation ends. Opponent shots are replayed from the broadcast shot
/// parameters, so both screens show the same motion.
class OnlineMode {
  OnlineMode(this.c, {required this.matchId, required this.token, this.onFinished, this.onFatal});

  final GameController c;
  final String matchId;

  /// Returns an access token; `refresh: true` forces a token refresh.
  final Future<String?> Function({bool refresh}) token;
  final VoidCallback? onFinished;
  final void Function(String message)? onFatal;

  late final JsonSocket _socket;
  StreamSubscription<Map<String, dynamic>>? _msgSub;
  StreamSubscription<SocketStatus>? _statusSub;
  int you = 0;
  int seq = 0;

  /// Tier of a ranked match, for "new match" from the result screen.
  String? tierSlug;
  bool _gotState = false;
  bool _awaitingOwnShot = false;
  bool _resync = false;
  bool _refreshTried = false;
  bool _finished = false;
  final List<VoidCallback> _queue = [];
  Timer? _aimTimer;
  bool _aimDirty = false;
  Timer? _placeTimer;
  (double, double, bool)? _placePending;
  int _rttMs = 0;

  int get latencyMs => _rttMs;

  Future<void> start() async {
    c.onShoot = _onShoot;
    c.onAimChanged = _onAimChanged;
    c.onCueMoved = _onCueMoved;
    c.setStatus('Joining table...');
    _socket = JsonSocket(() async {
      final t = await token();
      return Uri.parse('${AppConfig.wsBase}/ws/match/$matchId/?token=${Uri.encodeQueryComponent(t ?? '')}');
    });
    _msgSub = _socket.messages.listen(_onMessage);
    _statusSub = _socket.status.listen(_onStatus);
    await _socket.connect();
  }

  Future<void> _onStatus(SocketStatus s) async {
    switch (s) {
      case SocketStatus.connecting:
        c.setStatus(_gotState ? 'Reconnecting...' : 'Joining table...');
      case SocketStatus.reconnecting:
        c.setStatus('Connection lost. Reconnecting...');
      case SocketStatus.open:
        c.setStatus(_gotState ? null : 'Joining table...');
      case SocketStatus.failed:
        if (!_refreshTried) {
          _refreshTried = true;
          await token(refresh: true);
          await _socket.connect();
        } else {
          c.setStatus(null);
          onFatal?.call("You can't join this match.");
        }
      case SocketStatus.closed:
        break;
    }
  }

  void _onMessage(Map<String, dynamic> m) {
    switch (m['type']) {
      case 'state':
        _onState((m['state'] as Map).cast<String, dynamic>());
      case 'shot':
        _onShotMessage(m);
      case 'timeout':
        _onTimeout(m);
      case 'game_over':
        _whenIdle(() => _apply((m['state'] as Map).cast<String, dynamic>()));
      case 'aim':
        if (m['player'] != you) {
          final d = (m['dir'] as List).cast<num>();
          c.setRemoteAim(math.atan2(d[1].toDouble(), d[0].toDouble()), (m['power'] as num? ?? 0).toDouble());
        }
      case 'place':
        if (m['player'] != you) {
          final p = (m['pos'] as List).cast<num>();
          c.setRemoteCue(p[0].toDouble(), p[1].toDouble());
        }
      case 'emote':
        final e = Emote.byId('${m['id']}');
        final player = (m['player'] as num?)?.toInt();
        if (e != null && player != null) c.showEmote(player, e);
      case 'presence':
        final player = (m['player'] as num).toInt();
        final connected = m['connected'] == true;
        if (player != you) {
          c.setConnected(player, connected);
          if (!_finished) {
            c.showBanner(
              connected
                  ? GameBanner('${c.seats[player].name} is back', tone: BannerTone.good)
                  : GameBanner('${c.seats[player].name} disconnected', sub: 'They have 45 seconds to return', tone: BannerTone.bad),
            );
          }
        }
      case 'error':
        _onError(m);
      case 'pong':
        final t = (m['t'] as num?)?.toInt();
        if (t != null) _rttMs = DateTime.now().millisecondsSinceEpoch - t;
    }
  }

  /// Runs [action] now, or in order after the current shot animation.
  void _whenIdle(VoidCallback action) {
    if (c.animating || _queue.isNotEmpty) {
      _queue.add(action);
    } else {
      action();
    }
  }

  /// Runs queued actions until one of them starts another animation.
  void _drain() {
    while (_queue.isNotEmpty && !c.animating) {
      _queue.removeAt(0)();
    }
  }

  void _onState(Map<String, dynamic> st) {
    if (_resync || !c.animating) {
      _resync = false;
      c.abortPlayback();
      _queue.clear();
      _apply(st);
    } else {
      _queue.add(() => _apply(st));
    }
  }

  void _apply(Map<String, dynamic> st, {ShotOutcome? outcome, int? shooter}) {
    you = (st['you'] as num?)?.toInt() ?? you;
    c.localSeats = {you};
    seq = (st['seq'] as num).toInt();
    final players = (st['players'] as List).cast<Map>();
    for (var i = 0; i < 2; i++) {
      final p = players[i].cast<String, dynamic>();
      c.seats[i] = SeatInfo.fromServer(p);
      c.connected[i] = p['connected'] == true || i == you;
    }
    final tier = (st['tier'] as Map?)?.cast<String, dynamic>();
    tierSlug = st['kind'] == 'ranked' ? (tier?['slug'] as String?) : null;
    c.theme = TableTheme.fromServer(tier);
    final prize = (st['prize'] as num?)?.toInt() ?? 0;
    c.pot = prize > 0 ? prize : null;
    c.tableLabel = st['kind'] == 'friendly' ? 'Friendly match' : ((tier?['name'] as String?) ?? 'Ranked');
    final balls = BallSet.fromJson(st['balls'] as List);
    final rules = RulesState.fromJson((st['rules'] as Map).cast<String, dynamic>());
    c.setPosition(balls, rules, freshRack: !_gotState || outcome?.rerack == true);
    final first = !_gotState;
    _gotState = true;
    c.setStatus(null);

    if (st['status'] != 'active') {
      _finish(st);
      return;
    }
    if (outcome != null && shooter != null) c.announce(outcome, rules, shooter);
    c.beginTurn();
    c.setTurnTimer(Duration(milliseconds: (st['turn_time_left_ms'] as num).toInt()), (st['turn_seconds'] as num?)?.toDouble() ?? 30);
    if (first) {
      final breaker = c.nameOf(rules.current);
      final vsBot = c.seats.any((s) => s.isAi);
      if (rules.phase == Phase.breakShot && rules.shotNumber == 0) {
        c.showBanner(
          GameBanner(
            breaker == 'You' ? 'You break' : '$breaker breaks',
            sub: vsBot ? 'Bot match: normal stakes, no rating change' : 'Good luck!',
          ),
        );
      } else if (vsBot) {
        c.showBanner(GameBanner('Playing the CueRift bot', sub: 'Normal stakes, no rating change'));
      }
    }
  }

  void _onShotMessage(Map<String, dynamic> m) {
    final shooter = (m['shooter'] as num).toInt();
    final st = (m['state'] as Map).cast<String, dynamic>();
    final outcome = ShotOutcome.fromJson((m['outcome'] as Map).cast<String, dynamic>());
    if (shooter == you && _awaitingOwnShot) {
      // Our own prediction is already on screen.
      _awaitingOwnShot = false;
      _whenIdle(() => _apply(st, outcome: outcome, shooter: shooter));
      return;
    }
    final shot = ShotParams.fromJson((m['shot'] as Map).cast<String, dynamic>());
    final before = BallSet.fromJson(m['balls_before'] as List);
    final cue = ((st['players'] as List)[shooter] as Map)['cue'] as Map?;
    final mods = CueModifiers.fromJson(cue?.cast<String, dynamic>());
    _whenIdle(() {
      c.playShot(
        before,
        shot,
        mods,
        shooter: shooter,
        onDone: (_) {
          _apply(st, outcome: outcome, shooter: shooter);
          _drain();
        },
      );
    });
  }

  void _onTimeout(Map<String, dynamic> m) {
    final st = (m['state'] as Map).cast<String, dynamic>();
    final player = (m['player'] as num).toInt();
    final outcome = ShotOutcome.fromJson((m['outcome'] as Map).cast<String, dynamic>());
    _whenIdle(() => _apply(st, outcome: outcome, shooter: player));
  }

  void _onError(Map<String, dynamic> m) {
    final message = (m['message'] as String?) ?? 'Something went wrong.';
    if (_awaitingOwnShot) {
      // The server refused the shot; it sends a fresh state right after.
      _awaitingOwnShot = false;
      _resync = true;
    }
    c.showBanner(GameBanner(message, tone: BannerTone.bad));
  }

  void _finish(Map<String, dynamic> st) {
    if (_finished) return;
    _finished = true;
    final res = (st['result'] as Map?)?.cast<String, dynamic>() ?? const {};
    final rules = (st['rules'] as Map).cast<String, dynamic>();
    final winner = ((res['winner'] ?? rules['winner']) as num?)?.toInt() ?? 0;
    int pick(Object? list) => list is List && list.length > you ? (list[you] as num).toInt() : 0;
    c.finish(
      GameResult(
        winner: winner,
        reason: (res['reason'] ?? rules['end_reason'] ?? '') as String,
        youWon: winner == you,
        prize: (res['prize'] as num?)?.toInt() ?? 0,
        entryFee: (res['entry_fee'] as num?)?.toInt() ?? 0,
        ratingChange: pick(res['rating_change']),
        xp: pick(res['xp']),
      ),
    );
    onFinished?.call();
  }

  // ------------------------------------------------------------- outgoing

  void _onShoot(ShotParams shot) {
    final seat = c.rules.current;
    final start = c.balls.copy();
    _flushAim(force: true);
    final sent = _socket.send({'type': 'shot', 'seq': seq, 'shot': shot.toJson()});
    if (!sent) {
      c.showBanner(GameBanner('Not connected', sub: 'Your shot was not sent', tone: BannerTone.bad));
      c.beginTurn();
      return;
    }
    _awaitingOwnShot = true;
    c.playShot(
      start,
      shot,
      c.seats[seat].mods,
      shooter: seat,
      onDone: (_) {
        if (_queue.isNotEmpty) {
          _drain();
        } else if (_awaitingOwnShot) {
          c.setStatus('Waiting for the table...');
        }
      },
    );
  }

  void _onAimChanged() {
    _aimDirty = true;
    _aimTimer ??= Timer(const Duration(milliseconds: 80), _flushAim);
  }

  double _r(double v) => (v * 10000).roundToDouble() / 10000;

  void _flushAim({bool force = false}) {
    _aimTimer?.cancel();
    _aimTimer = null;
    if (!_aimDirty || !(c.canAim || force)) return;
    _aimDirty = false;
    _socket.send({
      'type': 'aim',
      'dir': [_r(math.cos(c.aim)), _r(math.sin(c.aim))],
      'power': _r(c.power),
      'spin': [_r(c.spinX), _r(c.spinY)],
    });
  }

  void _onCueMoved(double x, double y, bool dragging) {
    _placePending = (x, y, dragging);
    if (!dragging) {
      _flushPlace();
    } else {
      _placeTimer ??= Timer(const Duration(milliseconds: 80), _flushPlace);
    }
  }

  void _flushPlace() {
    _placeTimer?.cancel();
    _placeTimer = null;
    final p = _placePending;
    if (p == null) return;
    _placePending = null;
    _socket.send({
      'type': 'place',
      'pos': [_r(p.$1), _r(p.$2)],
      'dragging': p.$3,
    });
  }

  void sendEmote(String id) => _socket.send({'type': 'emote', 'id': id});

  void resign() => _socket.send({'type': 'resign'});

  Future<void> dispose() async {
    _aimTimer?.cancel();
    _placeTimer?.cancel();
    await _msgSub?.cancel();
    await _statusSub?.cancel();
    await _socket.close();
  }
}
