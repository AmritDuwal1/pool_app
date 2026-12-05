import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../game/painters/cue_painter.dart';
import '../models/models.dart';
import '../services/api.dart';
import '../services/audio.dart';
import '../state/providers.dart';

class ShopScreen extends ConsumerWidget {
  const ShopScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cues = ref.watch(cuesProvider);
    final profile = ref.watch(profileProvider);
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Column(
            children: [
              ScreenHeader(
                title: 'Cues',
                trailing: profile == null ? null : CoinChip(amount: profile.coins),
              ),
              Expanded(
                child: cues.when(
                  loading: () => const LoadingView(),
                  error: (e, _) => ErrorView(message: '$e', onRetry: () => ref.invalidate(cuesProvider)),
                  data: (items) => GridView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 440,
                      mainAxisExtent: 196,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                    ),
                    itemCount: items.length,
                    itemBuilder: (context, i) => _CueCard(cue: items[i], level: profile?.level ?? 1, coins: profile?.coins ?? 0),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CueCard extends ConsumerStatefulWidget {
  const _CueCard({required this.cue, required this.level, required this.coins});
  final CueItem cue;
  final int level;
  final int coins;

  @override
  ConsumerState<_CueCard> createState() => _CueCardState();
}

class _CueCardState extends ConsumerState<_CueCard> {
  bool _busy = false;

  Future<void> _buy() async {
    final cue = widget.cue;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Buy ${cue.name}?'),
        content: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Price: '),
            const CoinIcon(size: 16),
            Text(' ${formatCoinsFull(cue.price)}', style: const TextStyle(fontWeight: FontWeight.w800)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Buy')),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() async {
      final coins = await ref.read(apiProvider).buyCue(cue.slug);
      ref.read(authProvider.notifier).setCoins(coins);
      ref.read(audioProvider).play(Sfx.coins);
      await ref.read(apiProvider).equipCue(cue.slug);
      if (mounted) showToast(context, '${cue.name} is yours and equipped');
    });
  }

  Future<void> _equip() => _run(() async {
    await ref.read(apiProvider).equipCue(widget.cue.slug);
    if (mounted) showToast(context, '${widget.cue.name} equipped');
  });

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(cuesProvider);
      await ref.read(authProvider.notifier).refreshProfile();
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cue = widget.cue;
    final owned = cue.owned ?? false;
    final equipped = cue.equipped ?? false;
    final locked = !owned && widget.level < cue.minLevel;
    final affordable = widget.coins >= cue.price;

    Widget action;
    if (equipped) {
      action = const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_circle_rounded, color: AppColors.success, size: 18),
          SizedBox(width: 6),
          Text(
            'Equipped',
            style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.success),
          ),
        ],
      );
    } else if (owned) {
      action = GoldButton(label: 'Equip', compact: true, busy: _busy, onPressed: _equip);
    } else if (locked) {
      action = Text(
        'Level ${cue.minLevel}',
        style: const TextStyle(color: AppColors.textDim, fontWeight: FontWeight.w800),
      );
    } else {
      action = GoldButton(
        label: formatCoins(cue.price),
        compact: true,
        icon: Icons.shopping_bag_rounded,
        busy: _busy,
        onPressed: affordable ? _buy : null,
      );
    }

    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      borderColor: equipped ? AppColors.gold.withValues(alpha: 0.6) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(cue.name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              ),
              if (locked) const Icon(Icons.lock_rounded, size: 16, color: AppColors.textDim),
            ],
          ),
          Text(
            cue.description,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppColors.textDim, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Opacity(
            opacity: locked ? 0.5 : 1,
            child: CuePreview(design: cue.design, height: 24),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      StatMeter(label: 'POWER', value: cue.power),
                      const SizedBox(height: 4),
                      StatMeter(label: 'AIM', value: cue.aim),
                      const SizedBox(height: 4),
                      StatMeter(label: 'SPIN', value: cue.spin),
                      const SizedBox(height: 4),
                      StatMeter(label: 'TIME', value: cue.time),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                action,
              ],
            ),
          ),
        ],
      ),
    );
  }
}
