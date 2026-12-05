import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/brand.dart' show MiniTable;
import '../core/format.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../engine/engine.dart';
import '../models/models.dart';
import '../services/api.dart';
import '../services/audio.dart';
import '../state/providers.dart';

class LobbyScreen extends ConsumerWidget {
  const LobbyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final offline = auth is AuthOffline;
    final active = ref.watch(activeMatchProvider).value;
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Column(
              children: [
                const _TopBar(),
                if (active != null) _RejoinBanner(matchId: active),
                const SizedBox(height: 8),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: offline
                            ? GlassPanel(
                                child: ErrorView(
                                  message: '${auth.message}\nOnline play is unavailable, but you can still play offline.',
                                  onRetry: () => ref.read(authProvider.notifier).bootstrap(),
                                ),
                              )
                            : const _TierSection(),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(width: 244, child: _ModesColumn(offline: offline)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends ConsumerWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(profileProvider);
    final daily = ref.watch(dailyProvider).value;
    return SizedBox(
      height: 52,
      child: Row(
        children: [
          GestureDetector(
            onTap: p == null ? null : () => context.push('/profile'),
            child: Row(
              children: [
                PlayerAvatar(avatar: p?.avatar ?? 'a1', size: 44, ringColor: AppColors.gold),
                const SizedBox(width: 10),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p?.username ?? 'Offline', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    const SizedBox(height: 4),
                    if (p != null)
                      Row(
                        children: [
                          LevelBadge(level: p.level, size: 17),
                          const SizedBox(width: 6),
                          SizedBox(
                            width: 90,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: p.levelProgress,
                                minHeight: 6,
                                backgroundColor: AppColors.stroke,
                                color: AppColors.teal,
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ),
          ),
          const Spacer(),
          if (p != null) ...[
            _DailyButton(available: daily?.available ?? false),
            const SizedBox(width: 10),
            CoinChip(amount: p.coins, onAdd: () => _showDaily(context, ref)),
          ],
          const SizedBox(width: 4),
          IconButton(
            onPressed: () => context.push('/settings'),
            icon: const Icon(Icons.settings_rounded, color: AppColors.textDim),
            tooltip: 'Settings',
          ),
        ],
      ),
    );
  }
}

class _DailyButton extends ConsumerWidget {
  const _DailyButton({required this.available});
  final bool available;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GestureDetector(
      onTap: () => _showDaily(context, ref),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.night,
              border: Border.all(color: available ? AppColors.gold : AppColors.stroke),
            ),
            child: Icon(Icons.card_giftcard_rounded, color: available ? AppColors.goldLight : AppColors.textDim, size: 20),
          ),
          if (available) const Positioned(right: -1, top: -1, child: CircleAvatar(radius: 6, backgroundColor: AppColors.danger)),
        ],
      ),
    );
  }
}

Future<void> _showDaily(BuildContext context, WidgetRef ref) async {
  await showDialog<void>(context: context, builder: (_) => const _DailyDialog());
}

class _DailyDialog extends ConsumerStatefulWidget {
  const _DailyDialog();

  @override
  ConsumerState<_DailyDialog> createState() => _DailyDialogState();
}

class _DailyDialogState extends ConsumerState<_DailyDialog> {
  bool _busy = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _claim() async {
    setState(() => _busy = true);
    try {
      final res = await ref.read(apiProvider).claimDaily();
      ref.read(authProvider.notifier).setCoins((res['coins'] as num).toInt());
      ref.read(audioProvider).play(Sfx.coins);
      ref.invalidate(dailyProvider);
      if (mounted) {
        showToast(context, '+${res['reward']} coins collected');
        Navigator.pop(context);
      }
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final daily = ref.watch(dailyProvider);
    return Dialog(
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: GlassPanel(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
          child: daily.when(
            loading: () => const SizedBox(height: 160, child: LoadingView()),
            error: (e, _) => SizedBox(
              height: 160,
              child: ErrorView(message: '$e', onRetry: () => ref.invalidate(dailyProvider)),
            ),
            data: (d) {
              final today = ((d.streak - 1) % d.rewards.length);
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Daily reward', style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 4),
                  const Text('Come back every day: the reward grows with your streak.', style: TextStyle(color: AppColors.textDim)),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      for (var i = 0; i < d.rewards.length; i++)
                        Expanded(
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              color: i == today ? AppColors.gold.withValues(alpha: 0.18) : AppColors.night,
                              border: Border.all(
                                color: i == today ? AppColors.gold : (i < today ? AppColors.teal.withValues(alpha: 0.5) : AppColors.stroke),
                              ),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  'Day ${i + 1}',
                                  style: const TextStyle(fontSize: 11, color: AppColors.textDim, fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 6),
                                i < today
                                    ? const Icon(Icons.check_circle_rounded, color: AppColors.teal, size: 20)
                                    : const CoinIcon(size: 20),
                                const SizedBox(height: 6),
                                Text(formatCoins(d.rewards[i]), style: const TextStyle(fontWeight: FontWeight.w800)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (d.available)
                    GoldButton(label: 'Collect ${formatCoinsFull(d.reward)}', icon: Icons.redeem_rounded, busy: _busy, onPressed: _claim)
                  else
                    Text(
                      d.nextClaimAt == null
                          ? 'Come back tomorrow'
                          : 'Next reward in ${formatCountdown(d.nextClaimAt!.difference(DateTime.now()).isNegative ? Duration.zero : d.nextClaimAt!.difference(DateTime.now()))}',
                      style: const TextStyle(color: AppColors.goldLight, fontWeight: FontWeight.w700),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _RejoinBanner extends StatelessWidget {
  const _RejoinBanner({required this.matchId});
  final String matchId;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: GlassPanel(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        borderColor: AppColors.gold.withValues(alpha: 0.6),
        child: Row(
          children: [
            const Icon(Icons.sports_esports_rounded, color: AppColors.goldLight),
            const SizedBox(width: 10),
            const Expanded(
              child: Text('You have a match in progress.', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
            GoldButton(label: 'Rejoin', compact: true, onPressed: () => context.go('/game/online/$matchId')),
          ],
        ),
      ),
    );
  }
}

class _TierSection extends ConsumerWidget {
  const _TierSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tables = ref.watch(tablesProvider);
    final coins = ref.watch(profileProvider.select((p) => p?.coins ?? 0));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            'PLAY ONLINE',
            style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2, color: AppColors.textDim, fontSize: 12),
          ),
        ),
        Expanded(
          child: tables.when(
            loading: () => const LoadingView(),
            error: (e, _) => ErrorView(message: '$e', onRetry: () => ref.invalidate(tablesProvider)),
            // The row of tables fades out under the modes column.
            data: (tiers) => ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (r) =>
                  const LinearGradient(colors: [Colors.white, Colors.white, Colors.transparent], stops: [0, 0.9, 1]).createShader(r),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(right: 48),
                itemCount: tiers.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, i) => TierCard(tier: tiers[i], affordable: coins >= tiers[i].entryFee),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class TierCard extends StatelessWidget {
  const TierCard({super.key, required this.tier, required this.affordable});
  final TableTier tier;
  final bool affordable;

  @override
  Widget build(BuildContext context) {
    final locked = tier.locked;
    return SizedBox(
      width: 196,
      child: GlassPanel(
        padding: const EdgeInsets.all(12),
        borderColor: locked ? AppColors.stroke : tier.accent.withValues(alpha: 0.45),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Opacity(
                      opacity: locked ? 0.4 : 1,
                      child: MiniTable(cloth: tier.cloth, accent: tier.accent),
                    ),
                  ),
                  if (locked) const Center(child: Icon(Icons.lock_rounded, color: AppColors.textDim, size: 30)),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              tier.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
            ),
            Text(
              tier.tagline,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.textDim, fontSize: 11.5),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _Stake(label: 'ENTRY', amount: tier.entryFee),
                const Spacer(),
                _Stake(label: 'WIN', amount: tier.prize, highlight: true),
              ],
            ),
            const SizedBox(height: 10),
            // Same height whether it holds a button or a note, so every card
            // in the row lines up.
            SizedBox(
              height: 38,
              width: double.infinity,
              child: Center(
                child: locked
                    ? Text(
                        'Unlocks at level ${tier.minLevel}',
                        style: const TextStyle(color: AppColors.textDim, fontWeight: FontWeight.w700, fontSize: 12.5),
                      )
                    : GoldButton(
                        label: affordable ? 'Play' : 'Need coins',
                        compact: true,
                        icon: affordable ? Icons.play_arrow_rounded : null,
                        onPressed: affordable ? () => context.push('/matchmaking/${tier.slug}') : null,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stake extends StatelessWidget {
  const _Stake({required this.label, required this.amount, this.highlight = false});
  final String label;
  final int amount;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 9.5, color: AppColors.textFaint, fontWeight: FontWeight.w800, letterSpacing: 1),
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            const CoinIcon(size: 14),
            const SizedBox(width: 4),
            Text(
              formatCoins(amount),
              style: TextStyle(fontWeight: FontWeight.w900, color: highlight ? AppColors.goldLight : AppColors.text),
            ),
          ],
        ),
      ],
    );
  }
}

class _ModesColumn extends StatelessWidget {
  const _ModesColumn({required this.offline});
  final bool offline;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              _ModeTile(
                icon: Icons.smart_toy_rounded,
                title: 'Play the computer',
                subtitle: 'Three skill levels, offline',
                onTap: () => _pickLevel(context),
              ),
              _ModeTile(
                icon: Icons.group_rounded,
                title: 'Play a friend',
                subtitle: offline ? 'Needs a connection' : 'Private table with a code',
                onTap: offline ? null : () => context.push('/friends'),
              ),
              _ModeTile(
                icon: Icons.swap_horiz_rounded,
                title: 'Pass & play',
                subtitle: 'Two players, one device',
                onTap: () => context.push('/game/local'),
              ),
              _ModeTile(
                icon: Icons.school_rounded,
                title: 'Practice',
                subtitle: 'Free table, no rules',
                onTap: () => context.push('/game/practice'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _RoundLink(icon: Icons.storefront_rounded, label: 'Cues', onTap: offline ? null : () => context.push('/shop')),
            _RoundLink(icon: Icons.leaderboard_rounded, label: 'Ranks', onTap: offline ? null : () => context.push('/leaderboard')),
            _RoundLink(icon: Icons.person_rounded, label: 'Profile', onTap: offline ? null : () => context.push('/profile')),
          ],
        ),
      ],
    );
  }

  Future<void> _pickLevel(BuildContext context) async {
    final level = await showDialog<AiLevel>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: GlassPanel(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Choose your opponent', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 14),
                Row(
                  children: [
                    for (final (level, blurb, avatar) in const [
                      (AiLevel.rookie, 'Learning the ropes', 'a8'),
                      (AiLevel.hustler, 'Solid all-rounder', 'a4'),
                      (AiLevel.shark, 'Rarely misses', 'a11'),
                    ])
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => Navigator.pop(context, level),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                color: AppColors.night,
                                border: Border.all(color: AppColors.stroke),
                              ),
                              child: Column(
                                children: [
                                  PlayerAvatar(avatar: avatar, size: 52, icon: Icons.smart_toy_rounded),
                                  const SizedBox(height: 8),
                                  Text(level.name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                                  const SizedBox(height: 2),
                                  Text(
                                    blurb,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(color: AppColors.textDim, fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (level != null && context.mounted) context.push('/game/ai/${level.name.toLowerCase()}');
  }
}

class _ModeTile extends StatelessWidget {
  const _ModeTile({required this.icon, required this.title, required this.subtitle, this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Opacity(
        opacity: onTap == null ? 0.5 : 1,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: GlassPanel(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              radius: 16,
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), gradient: AppColors.goldGradient),
                    child: Icon(icon, color: const Color(0xFF2A1C05), size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
                        Text(subtitle, style: const TextStyle(color: AppColors.textDim, fontSize: 11.5)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: AppColors.textFaint),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoundLink extends StatelessWidget {
  const _RoundLink({required this.icon, required this.label, this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onTap == null ? 0.45 : 1,
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.panelHi,
                border: Border.all(color: AppColors.stroke),
              ),
              child: Icon(icon, color: AppColors.goldLight, size: 22),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(fontSize: 11, color: AppColors.textDim, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}
