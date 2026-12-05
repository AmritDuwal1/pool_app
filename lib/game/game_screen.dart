import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/theme.dart';
import '../core/widgets.dart';
import '../engine/engine.dart';
import '../state/providers.dart';
import '../state/settings.dart';
import 'game_controller.dart';
import 'game_models.dart';
import 'modes/local_mode.dart';
import 'modes/online_mode.dart';
import 'painters/game_painter.dart';
import 'table_view.dart';
import 'widgets/controls.dart';
import 'widgets/dialogs.dart';
import 'widgets/hud.dart';

class GameScreen extends ConsumerStatefulWidget {
  const GameScreen({super.key, required this.launch});
  final GameLaunch launch;

  @override
  ConsumerState<GameScreen> createState() => _GameScreenState();
}

enum _Drag { none, aim, place }

class _GameScreenState extends ConsumerState<GameScreen> with SingleTickerProviderStateMixin {
  late final GameController c;
  LocalMode? _local;
  OnlineMode? _online;
  late final Ticker _ticker;
  TableView? _view;
  bool _resultOpen = false;
  _Drag _drag = _Drag.none;
  double _angle0 = 0, _aim0 = 0;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(settingsProvider);
    final profile = ref.read(profileProvider);
    final me = profile != null ? SeatInfo.fromProfile(profile) : const SeatInfo(name: 'You', avatar: 'a1');
    final launch = widget.launch;

    late List<SeatInfo> seats;
    late Set<int> local;
    switch (launch.kind) {
      case GameKind.vsAi:
        seats = [me, SeatInfo.computer[launch.aiLevel!.name]!];
        local = {0};
      case GameKind.passAndPlay:
        seats = [SeatInfo(name: 'Player 1', avatar: me.avatar, cue: me.cue, mods: me.mods), const SeatInfo(name: 'Player 2', avatar: 'a2')];
        local = {0, 1};
      case GameKind.practice:
        seats = [me, me];
        local = {0};
      case GameKind.online:
        const waiting = SeatInfo(name: '...', avatar: 'a1');
        seats = [waiting, waiting];
        local = {};
    }

    c = GameController(
      kind: launch.kind,
      seats: seats,
      theme: TableTheme.lounge,
      localSeats: local,
      audio: ref.read(audioProvider),
      haptics: settings.haptics,
      fullGuide: settings.aimAssistOffline,
    );
    c.tableLabel = switch (launch.kind) {
      GameKind.vsAi => 'vs Computer · ${launch.aiLevel!.name}',
      GameKind.passAndPlay => 'Pass & Play',
      GameKind.practice => 'Practice',
      GameKind.online => '',
    };
    c.addListener(_onChange);
    _ticker = createTicker(c.tick)..start();

    if (launch.kind == GameKind.online) {
      final api = ref.read(apiProvider);
      _online = OnlineMode(
        c,
        matchId: launch.matchId!,
        token: ({bool refresh = false}) => api.accessToken(refresh: refresh),
        onFinished: () => ref.read(authProvider.notifier).refreshProfile(),
        onFatal: (msg) {
          if (!mounted) return;
          showToast(context, msg, error: true);
          context.go('/lobby');
        },
      );
      unawaited(_online!.start());
    } else {
      _local = LocalMode(c, level: launch.aiLevel)..start();
    }
  }

  void _onChange() {
    if (c.result != null && !_resultOpen) {
      _resultOpen = true;
      Future.delayed(const Duration(milliseconds: 900), () {
        if (mounted) _showResult();
      });
    }
  }

  Future<void> _showResult() async {
    final online = c.kind == GameKind.online;
    final choice = await showResultDialog(context, c, canRematch: true, rematchLabel: online ? 'New match' : 'Rematch');
    if (!mounted) return;
    if (choice == 'again') {
      if (online) {
        final tier = _online?.tierSlug;
        context.go(tier != null ? '/matchmaking/$tier' : '/lobby');
      } else {
        _resultOpen = false;
        _local!.restart();
      }
    } else {
      context.go('/lobby');
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _local?.dispose();
    unawaited(_online?.dispose());
    c.removeListener(_onChange);
    c.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------ gestures

  (double, double)? _toTable(Offset p) => _view?.toTable(p);

  void _onPanStart(DragStartDetails d) {
    final t = _toTable(d.localPosition);
    if (t == null) return;
    if (c.hitsCueBall(t.$1, t.$2)) {
      _drag = _Drag.place;
      c.startPlacing();
      return;
    }
    if (!c.canAim) return;
    _drag = _Drag.aim;
    _angle0 = math.atan2(t.$2 - c.balls.y[cueBall], t.$1 - c.balls.x[cueBall]);
    _aim0 = c.aim;
  }

  void _onPanUpdate(DragUpdateDetails d) {
    final t = _toTable(d.localPosition);
    if (t == null) return;
    switch (_drag) {
      case _Drag.place:
        c.movePlacement(t.$1, t.$2);
      case _Drag.aim:
        final dx = t.$1 - c.balls.x[cueBall], dy = t.$2 - c.balls.y[cueBall];
        // Too close to the cue ball to steer reliably.
        if (dx * dx + dy * dy < ballRadius * ballRadius * 4) return;
        c.setAim(_aim0 + (math.atan2(dy, dx) - _angle0));
      case _Drag.none:
        break;
    }
  }

  void _onPanEnd() {
    if (_drag == _Drag.place) c.endPlacing();
    _drag = _Drag.none;
  }

  void _onTap(TapUpDetails d) {
    final t = _toTable(d.localPosition);
    if (t == null || !c.canAim) return;
    if (c.onEight) {
      final pocket = c.pocketNear(t.$1, t.$2);
      if (pocket != null) {
        c.callPocket(pocket);
        return;
      }
    }
    if (c.hitsCueBall(t.$1, t.$2)) return;
    // Tapping a ball aims straight at its centre.
    var tx = t.$1, ty = t.$2;
    for (var i = 1; i < numBalls; i++) {
      if (!c.balls.active[i]) continue;
      final dx = c.balls.x[i] - tx, dy = c.balls.y[i] - ty;
      if (dx * dx + dy * dy < ballRadius * ballRadius * 2.2) {
        tx = c.balls.x[i];
        ty = c.balls.y[i];
        break;
      }
    }
    c.setAim(math.atan2(ty - c.balls.y[cueBall], tx - c.balls.x[cueBall]));
  }

  // --------------------------------------------------------------- menus

  Future<void> _openMenu() async {
    final online = c.kind == GameKind.online;
    final over = c.phase == GamePhase.over;
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => Consumer(
        builder: (context, ref, _) {
          final s = ref.watch(settingsProvider);
          final ctl = ref.read(settingsProvider.notifier);
          return Dialog(
            backgroundColor: Colors.transparent,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: GlassPanel(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Paused', style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
                    if (online)
                      const Padding(
                        padding: EdgeInsets.only(top: 4),
                        child: Text(
                          "The turn clock keeps running in online games.",
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.textDim, fontSize: 12.5),
                        ),
                      ),
                    const SizedBox(height: 10),
                    SwitchListTile(
                      value: s.sound,
                      onChanged: (v) => ctl.update(s.copyWith(sound: v)),
                      title: const Text('Sound'),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                    SwitchListTile(
                      value: s.leftHanded,
                      onChanged: (v) => ctl.update(s.copyWith(leftHanded: v)),
                      title: const Text('Left-handed controls'),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                    const SizedBox(height: 10),
                    GoldButton(label: 'Resume', icon: Icons.play_arrow_rounded, onPressed: () => Navigator.pop(context)),
                    const SizedBox(height: 10),
                    if (!over && c.kind != GameKind.practice)
                      TextButton.icon(
                        onPressed: () => Navigator.pop(context, 'resign'),
                        icon: const Icon(Icons.flag_rounded, color: AppColors.danger),
                        label: const Text('Resign', style: TextStyle(color: AppColors.danger)),
                      ),
                    TextButton.icon(
                      onPressed: () => Navigator.pop(context, 'leave'),
                      icon: const Icon(Icons.logout_rounded, color: AppColors.textDim),
                      label: Text(
                        over || c.kind == GameKind.practice ? 'Leave table' : 'Leave (counts as resigning)',
                        style: const TextStyle(color: AppColors.textDim),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    if (!mounted || choice == null) return;
    final settings = ref.read(settingsProvider);
    c.haptics = settings.haptics;
    if (choice == 'resign' || (choice == 'leave' && !over && c.kind != GameKind.practice)) {
      final ok = await confirmDialog(
        context,
        title: 'Resign this game?',
        message: online && (c.pot ?? 0) > 0 ? 'Your opponent wins and you lose your entry fee.' : 'Your opponent wins this game.',
        confirm: 'Resign',
      );
      if (!ok || !mounted) return;
      if (online) {
        _online!.resign();
      } else {
        _local!.resign();
      }
      if (choice == 'leave') {
        _resultOpen = true;
        if (mounted) context.go('/lobby');
      }
      return;
    }
    if (choice == 'leave' && mounted) context.go('/lobby');
  }

  Future<void> _openEmotes() async {
    final id = await showEmotePicker(context);
    if (id != null) _online?.sendEmote(id);
  }

  // --------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final leftHanded = ref.watch(settingsProvider.select((s) => s.leftHanded));
    const powerWidth = 72.0, aimWidth = 96.0;
    final powerPanel = SizedBox(
      width: powerWidth,
      child: PowerBar(c: c),
    );
    final aimPanel = SizedBox(
      width: aimWidth,
      child: Column(
        children: [
          const SizedBox(height: 6),
          SpinControl(c: c, size: 74),
          const SizedBox(height: 12),
          Expanded(
            child: Center(child: FineAimWheel(c: c)),
          ),
          if (c.kind == GameKind.practice)
            IconButton(
              tooltip: 'Re-rack',
              onPressed: () => _local?.rerack(),
              icon: const Icon(Icons.refresh_rounded, color: AppColors.textDim),
            ),
          const SizedBox(height: 8),
        ],
      ),
    );

    final table = LayoutBuilder(
      builder: (context, cons) {
        final view = TableView(Size(cons.maxWidth, cons.maxHeight));
        _view = view;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: _onTap,
          onPanStart: _onPanStart,
          onPanUpdate: _onPanUpdate,
          onPanEnd: (_) => _onPanEnd(),
          onPanCancel: _onPanEnd,
          child: RepaintBoundary(
            child: CustomPaint(painter: GamePainter(c, view), size: Size.infinite),
          ),
        );
      },
    );
    final leftWidth = leftHanded ? aimWidth : powerWidth;
    final rightWidth = leftHanded ? powerWidth : aimWidth;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _openMenu();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF04060C),
        body: Stack(
          children: [
            const Positioned.fill(child: _RoomBackdrop()),
            // The table lies beneath the HUD and the side panels: the cue
            // (longer than the table) slides under the controls instead of
            // painting over them. Empty parts of the overlay let touches
            // through to the table.
            Positioned.fill(
              child: SafeArea(
                child: Padding(padding: EdgeInsets.fromLTRB(leftWidth, GameHud.height, rightWidth, 4), child: table),
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  GameHud(
                    c: c,
                    onMenu: _openMenu,
                    trailing: c.kind == GameKind.online
                        ? IconButton(
                            onPressed: _openEmotes,
                            tooltip: 'Chat',
                            icon: const Icon(Icons.chat_bubble_rounded, color: AppColors.textDim),
                          )
                        : null,
                  ),
                  Expanded(
                    child: Row(children: leftHanded ? [aimPanel, const Spacer(), powerPanel] : [powerPanel, const Spacer(), aimPanel]),
                  ),
                  const SizedBox(height: 4),
                ],
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 74,
              child: IgnorePointer(
                child: Center(child: BannerView(c: c)),
              ),
            ),
            ListenableBuilder(
              listenable: c,
              builder: (context, _) {
                final status = c.statusText;
                if (status == null) return const SizedBox.shrink();
                return Positioned(
                  left: 0,
                  right: 0,
                  bottom: 18,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                      decoration: BoxDecoration(
                        color: const Color(0xE6070B16),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.stroke),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.gold)),
                          const SizedBox(width: 10),
                          Text(status, style: const TextStyle(fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Dim room with a pool of warm light over the table.
class _RoomBackdrop extends StatelessWidget {
  const _RoomBackdrop();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, 0.1),
          radius: 0.95,
          colors: [Color(0xFF1B2236), Color(0xFF0A0E19), Color(0xFF04060C)],
          stops: [0, 0.6, 1],
        ),
      ),
    );
  }
}
