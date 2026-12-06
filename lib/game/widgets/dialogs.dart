import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../game_controller.dart';
import '../game_models.dart';

String describeResult(GameResult r, GameController c) {
  final winner = c.nameOf(r.winner);
  final loser = c.nameOf(1 - r.winner);
  return switch (r.reason) {
    'eight_potted' => '$winner potted the 8-ball',
    'eight_early' => '$loser potted the 8-ball too early',
    'eight_foul' => '$loser fouled while potting the 8-ball',
    'eight_wrong_pocket' => "$loser's 8-ball dropped in the wrong pocket",
    'forfeit' => '$loser resigned',
    'disconnect' => '$loser left the match',
    'afk' => '$loser ran out of time',
    _ => '$winner won',
  };
}

Future<String?> showResultDialog(BuildContext context, GameController c, {required bool canRematch, String rematchLabel = 'Play again'}) {
  final r = c.result!;
  final won = r.youWon;
  final title = won == null ? '${c.seats[r.winner].name} wins' : (won ? 'Victory' : 'Defeat');
  final online = c.kind == GameKind.online;
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (context) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: GlassPanel(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 18),
          borderColor: won == false ? AppColors.stroke : AppColors.gold.withValues(alpha: 0.6),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                PlayerAvatar(
                  avatar: c.seats[r.winner].avatar,
                  size: 64,
                  ringColor: AppColors.gold,
                  icon: c.seats[r.winner].isAi ? Icons.smart_toy_rounded : null,
                ),
                const SizedBox(height: 10),
                ShaderMask(
                  shaderCallback: (rect) =>
                      (won == false ? const LinearGradient(colors: [AppColors.textDim, AppColors.text]) : AppColors.goldGradient)
                          .createShader(rect),
                  child: Text(
                    title.toUpperCase(),
                    style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: 2, color: Colors.white),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  describeResult(r, c),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.textDim),
                ),
                if (online) ...[
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      if (r.prize > 0)
                        _Reward(
                          icon: const CoinIcon(size: 18),
                          text: won == true ? '+${formatCoinsFull(r.prize)}' : '-${formatCoinsFull(r.entryFee)}',
                          good: won == true,
                        ),
                      _Reward(
                        icon: const Icon(Icons.bolt_rounded, size: 18, color: AppColors.teal),
                        text: '+${r.xp} XP',
                        good: true,
                      ),
                      if (r.ratingChange == 0 && c.seats.any((s) => s.isAi))
                        const _Reward(
                          icon: Icon(Icons.smart_toy_rounded, size: 18, color: AppColors.textDim),
                          text: 'Bot match: rating unchanged',
                          good: true,
                        ),
                      if (r.ratingChange != 0)
                        _Reward(
                          icon: const Icon(Icons.trending_up_rounded, size: 18, color: AppColors.textDim),
                          text: '${r.ratingChange > 0 ? '+' : ''}${r.ratingChange} rating',
                          good: r.ratingChange > 0,
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    GhostButton(label: 'Lobby', icon: Icons.home_rounded, onPressed: () => Navigator.of(context).pop('lobby')),
                    if (canRematch) ...[
                      const SizedBox(width: 12),
                      GoldButton(label: rematchLabel, icon: Icons.replay_rounded, onPressed: () => Navigator.of(context).pop('again')),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _Reward extends StatelessWidget {
  const _Reward({required this.icon, required this.text, required this.good});
  final Widget icon;
  final String text;
  final bool good;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.night,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.stroke),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          icon,
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(fontWeight: FontWeight.w800, color: good ? AppColors.text : AppColors.danger),
          ),
        ],
      ),
    );
  }
}

Future<bool> confirmDialog(BuildContext context, {required String title, required String message, required String confirm}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      content: Text(message, style: const TextStyle(color: AppColors.textDim)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirm, style: const TextStyle(color: AppColors.danger)),
        ),
      ],
    ),
  );
  return ok ?? false;
}

Future<String?> showEmotePicker(BuildContext context) {
  return showDialog<String>(
    context: context,
    barrierColor: Colors.black26,
    builder: (context) => Dialog(
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: GlassPanel(
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              for (final e in Emote.all)
                ActionChip(
                  avatar: Icon(e.icon, size: 16, color: AppColors.goldLight),
                  label: Text(e.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                  backgroundColor: AppColors.night,
                  side: const BorderSide(color: AppColors.stroke),
                  shape: const StadiumBorder(),
                  onPressed: () => Navigator.pop(context, e.id),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
