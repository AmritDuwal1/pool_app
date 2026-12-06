import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../engine/engine.dart';
import '../game_controller.dart';
import '../game_models.dart';
import '../painters/ball_painter.dart';

/// Top bar: both players, their groups, whose turn it is and the stakes.
class GameHud extends StatelessWidget {
  const GameHud({super.key, required this.c, required this.onMenu, this.trailing});
  final GameController c;
  final VoidCallback onMenu;
  final Widget? trailing;

  static const height = 58.0;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => SizedBox(
        height: height,
        child: Row(
          children: [
            IconButton(onPressed: onMenu, icon: const Icon(Icons.menu_rounded), color: AppColors.textDim, tooltip: 'Menu'),
            Expanded(child: SeatCard(c: c, seat: 0)),
            _CenterInfo(c: c),
            if (c.kind != GameKind.practice) Expanded(child: SeatCard(c: c, seat: 1, mirrored: true)) else const Spacer(),
            trailing ?? const SizedBox(width: 48),
          ],
        ),
      ),
    );
  }
}

class _CenterInfo extends StatelessWidget {
  const _CenterInfo({required this.c});
  final GameController c;

  @override
  Widget build(BuildContext context) {
    final pot = c.pot;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (pot != null && pot > 0)
            Container(
              padding: const EdgeInsets.fromLTRB(5, 3, 10, 3),
              decoration: BoxDecoration(
                color: AppColors.night,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.gold.withValues(alpha: 0.6)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CoinIcon(size: 18),
                  const SizedBox(width: 5),
                  Text(
                    formatCoins(pot),
                    style: const TextStyle(fontWeight: FontWeight.w900, color: AppColors.goldLight),
                  ),
                ],
              ),
            )
          else
            const SizedBox.shrink(),
          const SizedBox(height: 2),
          Text(
            c.tableLabel.toUpperCase(),
            style: const TextStyle(fontSize: 9.5, color: AppColors.textDim, fontWeight: FontWeight.w800, letterSpacing: 1.2),
          ),
        ],
      ),
    );
  }
}

/// Marks a computer-controlled seat, so nobody mistakes the bot for a person.
class BotTag extends StatelessWidget {
  const BotTag({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: AppColors.teal.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: AppColors.teal.withValues(alpha: 0.6)),
      ),
      child: const Text(
        'BOT',
        style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 1, color: AppColors.teal),
      ),
    );
  }
}

class SeatCard extends StatelessWidget {
  const SeatCard({super.key, required this.c, required this.seat, this.mirrored = false});
  final GameController c;
  final int seat;
  final bool mirrored;

  @override
  Widget build(BuildContext context) {
    final info = c.seats[seat];
    final active = c.rules.current == seat && c.phase != GamePhase.over && c.phase != GamePhase.loading;
    final away = !c.connected[seat];
    final emote = c.emotes[seat];
    final avatar = SizedBox(
      width: 46,
      height: 46,
      child: Stack(
        alignment: Alignment.center,
        children: [
          PlayerAvatar(avatar: info.avatar, size: 40, dimmed: away, icon: info.isAi ? Icons.smart_toy_rounded : null),
          Positioned.fill(child: CustomPaint(painter: _TimerRingPainter(c, seat))),
          if (away) const Icon(Icons.wifi_off_rounded, size: 18, color: AppColors.danger),
        ],
      ),
    );
    final details = Flexible(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: mirrored ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (mirrored) ...[
                if (info.isAi) ...[const BotTag(), const SizedBox(width: 4)],
                LevelBadge(level: info.level, size: 16),
                const SizedBox(width: 5),
              ],
              Flexible(
                child: Text(
                  c.nameOf(seat) == 'You' ? info.name : c.nameOf(seat),
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: active ? AppColors.text : AppColors.textDim),
                ),
              ),
              if (!mirrored) ...[
                const SizedBox(width: 5),
                LevelBadge(level: info.level, size: 16),
                if (info.isAi) ...[const SizedBox(width: 4), const BotTag()],
              ],
            ],
          ),
          const SizedBox(height: 4),
          GroupTray(c: c, seat: seat, alignEnd: mirrored),
        ],
      ),
    );
    final row = Row(
      mainAxisAlignment: mirrored ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: mirrored ? [details, const SizedBox(width: 8), avatar] : [avatar, const SizedBox(width: 8), details],
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: active ? AppColors.panelHi.withValues(alpha: 0.9) : Colors.transparent,
            border: Border.all(color: active ? AppColors.gold.withValues(alpha: 0.35) : Colors.transparent),
          ),
          child: row,
        ),
        if (emote != null)
          Positioned(
            top: 50,
            left: mirrored ? null : 4,
            right: mirrored ? 4 : null,
            child: _EmoteBubble(key: ValueKey(emote.$2), emote: emote.$1),
          ),
      ],
    );
  }
}

class _TimerRingPainter extends CustomPainter {
  _TimerRingPainter(this.c, this.seat) : super(repaint: c.frame);
  final GameController c;
  final int seat;

  @override
  void paint(Canvas canvas, Size size) {
    if (c.rules.current != seat || c.phase == GamePhase.over || c.phase == GamePhase.loading) return;
    final rect = (Offset.zero & size).deflate(1.5);
    if (c.turnDeadline == null || c.phase == GamePhase.shooting) {
      canvas.drawOval(
        rect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = AppColors.gold,
      );
      return;
    }
    final f = c.timeFraction;
    final color = f > 0.5
        ? AppColors.success
        : f > 0.2
        ? AppColors.gold
        : AppColors.danger;
    canvas.drawOval(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Colors.black.withValues(alpha: 0.5),
    );
    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * f,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _TimerRingPainter oldDelegate) => true;
}

/// The seat's group: balls still to pot, then the 8.
class GroupTray extends StatelessWidget {
  const GroupTray({super.key, required this.c, required this.seat, this.alignEnd = false});
  final GameController c;
  final int seat;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final group = c.rules.groups[seat];
    final active = c.balls.activeIdSet();
    final ids = group == null ? List<int?>.filled(7, null) : (group.balls.toList()..sort()).cast<int?>();
    final onEight = group != null && !group.balls.any(active.contains);
    final slots = <(int?, bool)>[for (final id in ids) (id, id != null && active.contains(id))];
    if (onEight) slots.add((eightBall, active.contains(eightBall)));
    return SizedBox(
      height: 15,
      child: CustomPaint(painter: _TrayPainter(slots, alignEnd), size: Size(slots.length * 16.0, 15)),
    );
  }
}

class _TrayPainter extends CustomPainter {
  _TrayPainter(this.slots, this.alignEnd);
  final List<(int?, bool)> slots;
  final bool alignEnd;
  static final _identity = Float64List.fromList([1, 0, 0, 0, 1, 0, 0, 0, 1]);

  @override
  void paint(Canvas canvas, Size size) {
    const r = 6.8;
    for (var k = 0; k < slots.length; k++) {
      final idx = alignEnd ? slots.length - 1 - k : k;
      final c = Offset(r + idx * 16.0, size.height / 2);
      final (id, onTable) = slots[k];
      if (id != null && onTable) {
        BallArt.instance.paintBall(canvas, id, c, r, _identity);
      } else {
        canvas.drawCircle(
          c,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = AppColors.stroke,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TrayPainter oldDelegate) => true;
}

class _EmoteBubble extends StatelessWidget {
  const _EmoteBubble({super.key, required this.emote});
  final Emote emote;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutBack,
      builder: (context, v, child) => Transform.scale(scale: v, alignment: Alignment.topCenter, child: child),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 10)],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(emote.icon, size: 16, color: AppColors.goldDeep),
            const SizedBox(width: 6),
            Text(
              emote.label,
              style: const TextStyle(color: Color(0xFF1A1F2E), fontWeight: FontWeight.w800, fontSize: 12.5),
            ),
          ],
        ),
      ),
    );
  }
}

/// Centre-screen announcement.
class BannerView extends StatelessWidget {
  const BannerView({super.key, required this.c});
  final GameController c;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final b = c.banner;
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          transitionBuilder: (child, anim) => FadeTransition(
            opacity: anim,
            child: ScaleTransition(scale: Tween(begin: 0.85, end: 1.0).animate(anim), child: child),
          ),
          child: b == null
              ? const SizedBox.shrink()
              : Container(
                  key: ValueKey(b.id),
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xE6070B16),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: switch (b.tone) {
                        BannerTone.good => AppColors.success.withValues(alpha: 0.7),
                        BannerTone.bad => AppColors.danger.withValues(alpha: 0.7),
                        BannerTone.info => AppColors.gold.withValues(alpha: 0.5),
                      },
                    ),
                    boxShadow: const [BoxShadow(color: Color(0x88000000), blurRadius: 20)],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(b.text, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, letterSpacing: 0.2)),
                      if (b.sub != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          b.sub!,
                          style: const TextStyle(fontSize: 12.5, color: AppColors.textDim, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ],
                  ),
                ),
        );
      },
    );
  }
}
