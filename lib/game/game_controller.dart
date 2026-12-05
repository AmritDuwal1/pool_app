import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../engine/engine.dart';
import '../services/audio.dart';
import 'ball_orientation.dart';
import 'game_models.dart';
import 'painters/table_painter.dart';
import 'playback.dart';
import 'table_view.dart';

class FrameSignal extends ChangeNotifier {
  void ping() => notifyListeners();
}

class _Tween {
  _Tween(this.duration, this.apply);
  final double duration;
  final void Function(double u) apply;
  final completer = Completer<void>();
  double elapsed = 0;
}

/// Table state, input handling and animation for one game.
///
/// A mode (local or online) owns the rules flow: it receives shots through
/// [onShoot], animates them with [playShot] and moves the game on with
/// [setPosition] / [beginTurn]. Rendering reads straight from this object
/// every frame ([frame] ticks at display rate); widgets listen to it for
/// coarser changes (turns, banners, results).
class GameController extends ChangeNotifier {
  GameController({
    required this.kind,
    required List<SeatInfo> seats,
    required this.theme,
    required this.localSeats,
    this.audio,
    this.haptics = true,
    this.fullGuide = true,
  }) : seats = List.of(seats);

  final GameKind kind;
  final List<SeatInfo> seats;
  TableTheme theme;

  /// Seats this device controls.
  Set<int> localSeats;
  AudioService? audio;
  bool haptics;

  /// Long guidelines regardless of the cue (offline aim assist).
  bool fullGuide;

  final table = TableGeometry.standard;
  final frame = FrameSignal();
  final orientations = BallOrientations();

  BallSet balls = BallSet();
  RulesState rules = RulesState();
  GamePhase phase = GamePhase.loading;
  int _ballsVersion = 0;

  /// Bumped on every turn change; async scripts stop when it moves on.
  int turnGen = 0;

  // ------------------------------------------------------------ aiming
  double aim = 0;
  double power = 0;
  bool poweringUp = false;
  double spinX = 0, spinY = 0;
  int? calledPocket;
  bool placingCue = false;
  bool placementValid = true;
  double _validX = 0, _validY = 0;

  // ------------------------------------------- opponent's aim (online/AI)
  double? remoteAim;
  double _remoteTarget = 0;
  double remotePower = 0;
  bool showRemoteCue = false;

  // ---------------------------------------------------------- animation
  ShotPlayback? playback;
  SimResult? _pending;
  void Function(SimResult)? _onDone;
  double strikeT = -1;
  double strikeAim = 0;
  double strikePower = 0;
  int strikeSeat = 0;
  double cueFade = 0;
  final List<_Tween> _tweens = [];
  Duration? _lastTick;
  double clock = 0;

  // -------------------------------------------------------------- timer
  DateTime? turnDeadline;
  double turnSeconds = 30;

  // ------------------------------------------------------- presentation
  /// Coins at stake (online ranked) and a short label for the HUD.
  int? pot;
  String tableLabel = '';
  GameBanner? banner;
  GameResult? result;
  final Map<int, (Emote, int)> emotes = {};
  final List<bool> connected = [true, true];
  String? statusText;
  Timer? _bannerTimer;
  final Map<int, Timer> _emoteTimers = {};
  bool _disposed = false;

  // ------------------------------------------------------ mode callbacks
  void Function(ShotParams shot)? onShoot;
  VoidCallback? onAimChanged;
  void Function(double x, double y, bool dragging)? onCueMoved;

  ui.Picture? _tablePicture;
  TableView? _pictureView;
  TableTheme? _pictureTheme;

  // ================================================================ queries

  int get current => rules.current;
  bool get isLocalTurn => localSeats.contains(rules.current);
  bool get canAim => phase == GamePhase.aiming && isLocalTurn && !_disposed;
  bool get canPlaceCue => canAim && rules.ballInHand;
  bool get enforceTargets => kind != GameKind.practice;
  int get ballsVersion => _ballsVersion;

  bool get onEight => rules.phase == Phase.play && kind != GameKind.practice && isOnEight(rules, rules.current, balls.activeIdSet());

  Set<int> get targets {
    final active = balls.activeIdSet();
    return legalTargets(rules, rules.current, active).where(active.contains).toSet();
  }

  /// The local viewer's seat (pass & play: whoever is shooting).
  int get viewerSeat => kind == GameKind.passAndPlay ? rules.current : (localSeats.isEmpty ? 0 : localSeats.first);

  String nameOf(int seat) {
    if (kind == GameKind.passAndPlay || kind == GameKind.practice) return seats[seat].name;
    return localSeats.contains(seat) ? 'You' : seats[seat].name;
  }

  double get timeFraction {
    final d = turnDeadline;
    if (d == null) return 1;
    final left = d.difference(DateTime.now()).inMilliseconds / 1000.0;
    return (left / turnSeconds).clamp(0.0, 1.0);
  }

  ui.Picture tablePicture(TableView view) {
    if (_tablePicture == null || _pictureView != view || _pictureTheme != theme) {
      _tablePicture?.dispose();
      _tablePicture = buildTablePicture(view, theme);
      _pictureView = view;
      _pictureTheme = theme;
    }
    return _tablePicture!;
  }

  // ----------------------------------------------------------- prediction

  AimPrediction? _prediction;
  (double, double, double, int)? _predKey;

  /// Guideline for whichever aim is on display.
  AimPrediction? predictionFor(double angle) {
    if (!balls.active[cueBall]) return null;
    final key = (angle, balls.x[0], balls.y[0], _ballsVersion);
    if (_predKey != key) {
      _prediction = predictAim(balls, math.cos(angle), math.sin(angle), table: table, bounces: 1);
      _predKey = key;
    }
    return _prediction;
  }

  /// Pocket the 8-ball would head for on the current aim.
  int? get suggestedPocket {
    if (!onEight) return null;
    final p = predictionFor(canAim ? aim : (remoteAim ?? aim));
    if (p == null || p.hitBall != eightBall || p.objDirX == null) return null;
    final ox = balls.x[eightBall], oy = balls.y[eightBall];
    final dx = p.objDirX!, dy = p.objDirY!;
    int? best;
    var bestAlong = double.infinity;
    for (var k = 0; k < table.pockets.length; k++) {
      final pk = table.pockets[k];
      final vx = pk.x - ox, vy = pk.y - oy;
      final along = vx * dx + vy * dy;
      if (along <= 0) continue;
      final perp = (vx * dy - vy * dx).abs();
      if (perp < 0.075 && along < bestAlong) {
        bestAlong = along;
        best = k;
      }
    }
    return best;
  }

  /// Pocket whose hole is near a table point (for calling the 8).
  int? pocketNear(double x, double y) {
    int? best;
    var bestD = 0.085 * 0.085;
    for (var k = 0; k < table.pockets.length; k++) {
      final pk = table.pockets[k];
      final hx = pk.isSide ? 0.0 : pk.x.sign * (table.halfLength + 0.012);
      final hy = pk.isSide ? pk.y.sign * (table.halfWidth + 0.042) : pk.y.sign * (table.halfWidth + 0.012);
      final d = (hx - x) * (hx - x) + (hy - y) * (hy - y);
      if (d < bestD) {
        bestD = d;
        best = k;
      }
    }
    return best;
  }

  // ============================================================ state

  void setPosition(BallSet b, RulesState r, {bool freshRack = false}) {
    balls = b;
    rules = r;
    _ballsVersion++;
    if (freshRack) orientations.reset(math.Random());
    for (var i = 0; i < numBalls; i++) {
      orientations.forget(i);
    }
    notifyListeners();
  }

  /// Starts the turn of [rules.current]: local seats get control, others wait.
  void beginTurn() {
    turnGen++;
    _cancelTweens();
    power = 0;
    poweringUp = false;
    spinX = 0;
    spinY = 0;
    calledPocket = null;
    placingCue = false;
    showRemoteCue = false;
    remoteAim = null;
    remotePower = 0;
    if (rules.isOver) {
      phase = GamePhase.over;
      turnDeadline = null;
      notifyListeners();
      return;
    }
    if (rules.ballInHand) {
      final ok = balls.active[cueBall] && validateCuePlacement(balls, balls.x[cueBall], balls.y[cueBall], rules.kitchenOnly, table: table);
      if (!ok) {
        final (x, y) = defaultCuePosition(balls, table: table, kitchen: rules.kitchenOnly);
        balls.x[cueBall] = x;
        balls.y[cueBall] = y;
        balls.active[cueBall] = true;
        orientations.forget(cueBall);
        _ballsVersion++;
      }
      _validX = balls.x[cueBall];
      _validY = balls.y[cueBall];
      placementValid = true;
    }
    phase = isLocalTurn ? GamePhase.aiming : GamePhase.waiting;
    aim = _defaultAim();
    notifyListeners();
  }

  double _defaultAim() {
    final cx = balls.x[cueBall], cy = balls.y[cueBall];
    if (rules.phase == Phase.breakShot) return math.atan2(-cy, table.footSpotX - cx);
    var best = double.infinity;
    double? angle;
    for (final t in targets) {
      final dx = balls.x[t] - cx, dy = balls.y[t] - cy;
      final d = dx * dx + dy * dy;
      if (d < best && pathClear(balls, cx, cy, balls.x[t], balls.y[t], {cueBall, t})) {
        best = d;
        angle = math.atan2(dy, dx);
      }
    }
    if (angle == null) {
      for (final t in targets) {
        final dx = balls.x[t] - cx, dy = balls.y[t] - cy;
        final d = dx * dx + dy * dy;
        if (d < best) {
          best = d;
          angle = math.atan2(dy, dx);
        }
      }
    }
    return angle ?? aim;
  }

  void setTurnTimer(Duration left, double total) {
    turnSeconds = total;
    turnDeadline = DateTime.now().add(left);
  }

  void clearTurnTimer() => turnDeadline = null;

  // ============================================================ input

  void setAim(double angle) {
    if (!canAim) return;
    aim = math.atan2(math.sin(angle), math.cos(angle));
    onAimChanged?.call();
  }

  void rotateAim(double delta) => setAim(aim + delta);

  void setSpin(double x, double y) {
    if (!canAim) return;
    final l = math.sqrt(x * x + y * y);
    if (l > 1) {
      x /= l;
      y /= l;
    }
    spinX = x;
    spinY = y;
    onAimChanged?.call();
    notifyListeners();
  }

  void setPower(double p) {
    if (!canAim) return;
    power = p.clamp(0.0, 1.0);
    poweringUp = power > 0;
    onAimChanged?.call();
  }

  void releasePower() {
    if (!canAim) return;
    final p = power;
    poweringUp = false;
    if (p < 0.03) {
      power = 0;
      onAimChanged?.call();
      return;
    }
    shoot(p);
  }

  bool hitsCueBall(double x, double y) {
    if (!canPlaceCue) return false;
    final dx = x - balls.x[cueBall], dy = y - balls.y[cueBall];
    return dx * dx + dy * dy < (ballRadius * 3.4) * (ballRadius * 3.4);
  }

  void startPlacing() {
    if (!canPlaceCue) return;
    placingCue = true;
    notifyListeners();
  }

  void movePlacement(double x, double y) {
    if (!canPlaceCue) return;
    final maxX = rules.kitchenOnly ? table.headStringX : table.halfLength - ballRadius;
    x = x.clamp(-table.halfLength + ballRadius, maxX);
    y = y.clamp(-table.halfWidth + ballRadius, table.halfWidth - ballRadius);
    balls.x[cueBall] = x;
    balls.y[cueBall] = y;
    balls.active[cueBall] = true;
    _ballsVersion++;
    placementValid = validateCuePlacement(balls, x, y, rules.kitchenOnly, table: table);
    if (placementValid) {
      _validX = x;
      _validY = y;
    }
    orientations.moveTo(cueBall, x, y);
    onCueMoved?.call(x, y, true);
  }

  void endPlacing() {
    if (!placingCue) return;
    placingCue = false;
    if (!placementValid) {
      balls.x[cueBall] = _validX;
      balls.y[cueBall] = _validY;
      placementValid = true;
      orientations.forget(cueBall);
      _ballsVersion++;
    }
    onCueMoved?.call(balls.x[cueBall], balls.y[cueBall], false);
    notifyListeners();
  }

  void callPocket(int pocket) {
    if (!canAim || !onEight) return;
    calledPocket = pocket;
    if (haptics) HapticFeedback.selectionClick();
    notifyListeners();
  }

  void shoot(double p) {
    if (!canAim) return;
    int? pocket;
    if (onEight) {
      pocket = calledPocket ?? suggestedPocket;
      if (pocket == null) {
        power = 0;
        showBanner(GameBanner('Call your pocket', sub: 'Tap the pocket you want the 8-ball in', tone: BannerTone.bad));
        return;
      }
      calledPocket = pocket;
    }
    final shot = ShotParams(
      dirX: math.cos(aim),
      dirY: math.sin(aim),
      power: p,
      spinX: spinX,
      spinY: spinY,
      cueX: rules.ballInHand ? balls.x[cueBall] : null,
      cueY: rules.ballInHand ? balls.y[cueBall] : null,
      calledPocket: pocket,
    ).quantized();
    phase = GamePhase.shooting;
    notifyListeners();
    onShoot?.call(shot);
  }

  // ======================================================= remote display

  void setRemoteAim(double angle, double pw) {
    _remoteTarget = angle;
    remoteAim ??= angle;
    remotePower = pw;
    showRemoteCue = true;
  }

  void setRemoteCue(double x, double y) {
    if (isLocalTurn || phase == GamePhase.shooting) return;
    balls.x[cueBall] = x;
    balls.y[cueBall] = y;
    balls.active[cueBall] = true;
    orientations.moveTo(cueBall, x, y);
    _ballsVersion++;
  }

  // ========================================================== animation

  /// Simulates [shot] from [start] and plays it back. [onDone] gets the raw
  /// result once every ball has stopped (and sunk).
  SimResult playShot(
    BallSet start,
    ShotParams shot,
    CueModifiers mods, {
    required int shooter,
    required void Function(SimResult res) onDone,
  }) {
    final res = runShot(start, shot, table: table, powerMult: mods.powerMult, tipOffset: mods.tipOffset, record: true);
    balls = start.copy();
    if (shot.cueX != null && shot.cueY != null) {
      balls.x[cueBall] = shot.cueX!;
      balls.y[cueBall] = shot.cueY!;
      balls.active[cueBall] = true;
    }
    _ballsVersion++;
    _cancelTweens();
    strikeAim = math.atan2(shot.dirY, shot.dirX);
    strikePower = shot.power;
    strikeSeat = shooter;
    strikeT = 0;
    // The slider springs back; the strike animates from [strikePower].
    power = 0;
    poweringUp = false;
    cueFade = 0;
    _pending = res;
    _onDone = onDone;
    phase = GamePhase.shooting;
    showRemoteCue = false;
    placingCue = false;
    turnDeadline = null;
    notifyListeners();
    return res;
  }

  /// Stops any running playback without calling its completion.
  void abortPlayback() {
    playback = null;
    _pending = null;
    _onDone = null;
    strikeT = -1;
    cueFade = 0;
  }

  bool get animating => playback != null || strikeT >= 0;

  static const strikeDuration = 0.085;

  /// Driven by the screen's ticker.
  void tick(Duration elapsed) {
    if (_disposed) return;
    final step = _lastTick == null ? 0.0 : ((elapsed - _lastTick!).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _lastTick = elapsed;
    clock += step;

    if (strikeT >= 0) {
      strikeT += step;
      if (strikeT >= strikeDuration) {
        strikeT = -1;
        cueFade = 1;
        final res = _pending;
        if (res != null) {
          playback = ShotPlayback(res, table);
          audio?.play(Sfx.cueStrike, intensity: 0.35 + 0.65 * strikePower);
          if (haptics) HapticFeedback.lightImpact();
        }
      }
    } else if (cueFade > 0) {
      cueFade = math.max(0, cueFade - step / 0.35);
    }

    final pb = playback;
    if (pb != null) {
      pb.advance(step, _onEvent);
      for (var i = 0; i < numBalls; i++) {
        final p = pb.ballAt(i);
        if (p != null) orientations.moveTo(i, p.$1, p.$2);
      }
      if (pb.finished) {
        playback = null;
        final res = _pending!;
        final done = _onDone;
        _pending = null;
        _onDone = null;
        balls = res.balls.copy();
        _ballsVersion++;
        done?.call(res);
      }
    }

    if (_tweens.isNotEmpty) {
      for (final t in List.of(_tweens)) {
        t.elapsed += step;
        final u = (t.elapsed / t.duration).clamp(0.0, 1.0);
        t.apply(u * u * (3 - 2 * u));
        if (u >= 1) {
          _tweens.remove(t);
          if (!t.completer.isCompleted) t.completer.complete();
        }
      }
    }

    final ra = remoteAim;
    if (ra != null && showRemoteCue) {
      var d = _remoteTarget - ra;
      d = math.atan2(math.sin(d), math.cos(d));
      remoteAim = ra + d * math.min(1.0, step * 14);
    }
    frame.ping();
  }

  void _onEvent(SimEvent e) {
    switch (e.kind) {
      case SimEventKind.hit:
        audio?.play(Sfx.ballHit, intensity: (e.speed / 2.6).clamp(0.0, 1.0));
      case SimEventKind.rail:
        audio?.play(Sfx.cushion, intensity: (e.speed / 3.2).clamp(0.0, 0.9));
      case SimEventKind.pocket:
        audio?.play(Sfx.pocket, intensity: 0.9);
        if (haptics) HapticFeedback.selectionClick();
    }
  }

  /// Runs [apply] with an eased 0..1 over [seconds] of animation time.
  Future<void> tween(double seconds, void Function(double u) apply) {
    final t = _Tween(math.max(0.001, seconds), apply);
    _tweens.add(t);
    return t.completer.future;
  }

  void _cancelTweens() {
    for (final t in _tweens) {
      if (!t.completer.isCompleted) t.completer.complete();
    }
    _tweens.clear();
  }

  /// Shows the computer "thinking" with the cue: optionally carries the cue
  /// ball to its spot, swings the aim round, then draws the cue back.
  Future<bool> scriptAim(ShotParams shot, {required int gen}) async {
    final target = math.atan2(shot.dirY, shot.dirX);
    showRemoteCue = true;
    remoteAim ??= aim;
    remotePower = 0;
    if (shot.cueX != null && shot.cueY != null) {
      final sx = balls.active[cueBall] ? balls.x[cueBall] : shot.cueX!;
      final sy = balls.active[cueBall] ? balls.y[cueBall] : shot.cueY!;
      await tween(0.45, (u) => setRemoteCue(sx + (shot.cueX! - sx) * u, sy + (shot.cueY! - sy) * u));
      if (gen != turnGen) return false;
    }
    final from = remoteAim!;
    var delta = target - from;
    delta = math.atan2(math.sin(delta), math.cos(delta));
    await tween(0.35 + delta.abs() * 0.25, (u) => _remoteTarget = remoteAim = from + delta * u);
    if (gen != turnGen) return false;
    await tween(0.25, (_) {});
    if (gen != turnGen) return false;
    await tween(0.45, (u) => remotePower = shot.power * u);
    return gen == turnGen;
  }

  // ======================================================== presentation

  void showBanner(GameBanner b, {Duration hold = const Duration(milliseconds: 2200)}) {
    banner = b;
    notifyListeners();
    _bannerTimer?.cancel();
    _bannerTimer = Timer(hold, () {
      if (_disposed || banner?.id != b.id) return;
      banner = null;
      notifyListeners();
    });
  }

  void showEmote(int seat, Emote e) {
    emotes[seat] = (e, DateTime.now().millisecondsSinceEpoch);
    notifyListeners();
    _emoteTimers[seat]?.cancel();
    _emoteTimers[seat] = Timer(const Duration(milliseconds: 2600), () {
      if (_disposed) return;
      emotes.remove(seat);
      notifyListeners();
    });
  }

  void setConnected(int seat, bool value) {
    connected[seat] = value;
    notifyListeners();
  }

  void setStatus(String? text) {
    if (statusText == text) return;
    statusText = text;
    notifyListeners();
  }

  /// Banner describing what a shot did.
  void announce(ShotOutcome out, RulesState next, int shooter) {
    if (next.isOver) return;
    final mover = next.current;
    final moverName = nameOf(mover);
    final yours = moverName == 'You';
    final turnLine = kind == GameKind.practice
        ? null
        : yours
        ? 'Your turn'
        : "$moverName's turn";
    if (out.rerack) {
      showBanner(GameBanner('Illegal break', sub: 'Re-rack. ${yours ? 'You break' : '$moverName breaks'}', tone: BannerTone.bad));
    } else if (out.foul != null) {
      final hand = next.kitchenOnly ? 'behind the line' : 'anywhere';
      showBanner(
        GameBanner(
          Foul.describe(out.foul!),
          sub: kind == GameKind.practice ? 'Ball in hand' : '${yours ? 'You have' : '$moverName has'} ball in hand $hand',
          tone: BannerTone.bad,
        ),
      );
    } else if (out.groupsAssigned) {
      final g = next.groups[shooter]!;
      final who = nameOf(shooter);
      showBanner(GameBanner(who == 'You' ? 'You are ${g.label}' : '$who: ${g.label}', sub: turnLine, tone: BannerTone.good));
    } else if (out.respotted.contains(eightBall)) {
      showBanner(GameBanner('8-ball spotted', sub: turnLine));
    } else if (!out.continues && turnLine != null) {
      showBanner(GameBanner(turnLine, tone: yours ? BannerTone.good : BannerTone.info), hold: const Duration(milliseconds: 1400));
    }
    if (!out.continues && yours && kind != GameKind.passAndPlay && shooter != mover) {
      audio?.play(Sfx.turn, intensity: 0.7);
    }
  }

  void finish(GameResult r) {
    result = r;
    phase = GamePhase.over;
    turnDeadline = null;
    power = 0;
    showRemoteCue = false;
    final won = r.youWon ?? true;
    audio?.play(won ? Sfx.win : Sfx.lose);
    if (haptics) HapticFeedback.heavyImpact();
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    turnGen++;
    _cancelTweens();
    _bannerTimer?.cancel();
    for (final t in _emoteTimers.values) {
      t.cancel();
    }
    _tablePicture?.dispose();
    frame.dispose();
    super.dispose();
  }
}
