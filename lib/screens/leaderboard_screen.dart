import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../models/models.dart';
import '../state/providers.dart';

class LeaderboardScreen extends ConsumerStatefulWidget {
  const LeaderboardScreen({super.key});

  @override
  ConsumerState<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends ConsumerState<LeaderboardScreen> {
  String _by = 'rating';

  @override
  Widget build(BuildContext context) {
    final board = ref.watch(leaderboardProvider(_by));
    final me = ref.watch(profileProvider);
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Column(
            children: [
              ScreenHeader(
                title: 'Leaderboard',
                trailing: SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'rating', label: Text('Rating')),
                    ButtonSegment(value: 'wins', label: Text('Wins')),
                    ButtonSegment(value: 'coins', label: Text('Coins won')),
                  ],
                  selected: {_by},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => setState(() => _by = s.first),
                  style: SegmentedButton.styleFrom(
                    selectedBackgroundColor: AppColors.gold.withValues(alpha: 0.2),
                    selectedForegroundColor: AppColors.goldLight,
                    side: const BorderSide(color: AppColors.stroke),
                  ),
                ),
              ),
              Expanded(
                child: board.when(
                  loading: () => const LoadingView(),
                  error: (e, _) => ErrorView(message: '$e', onRetry: () => ref.invalidate(leaderboardProvider(_by))),
                  data: (b) => Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Column(
                      children: [
                        Expanded(
                          child: b.entries.isEmpty
                              ? const Center(
                                  child: Text('No ranked games played yet.', style: TextStyle(color: AppColors.textDim)),
                                )
                              : ListView.separated(
                                  itemCount: b.entries.length,
                                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                                  itemBuilder: (context, i) => _Row(e: b.entries[i], by: _by, isMe: b.entries[i].id == me?.id),
                                ),
                        ),
                        if (b.myRank != null && me != null) ...[
                          const SizedBox(height: 8),
                          _Row(
                            e: LeaderboardEntry(
                              rank: b.myRank!,
                              value: b.myValue ?? 0,
                              username: me.username,
                              avatar: me.avatar,
                              level: me.level,
                              id: me.id,
                            ),
                            by: _by,
                            isMe: true,
                          ),
                        ],
                      ],
                    ),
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

class _Row extends StatelessWidget {
  const _Row({required this.e, required this.by, required this.isMe});
  final LeaderboardEntry e;
  final String by;
  final bool isMe;

  @override
  Widget build(BuildContext context) {
    final medal = switch (e.rank) {
      1 => const Color(0xFFF6D58C),
      2 => const Color(0xFFC9D1DC),
      3 => const Color(0xFFD9925B),
      _ => null,
    };
    return GlassPanel(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      radius: 14,
      borderColor: isMe ? AppColors.gold.withValues(alpha: 0.6) : null,
      child: Row(
        children: [
          SizedBox(
            width: 44,
            child: Text(
              '#${e.rank}',
              style: TextStyle(fontWeight: FontWeight.w900, color: medal ?? AppColors.textDim, fontSize: 15),
            ),
          ),
          PlayerAvatar(avatar: e.avatar, size: 34, ringColor: medal),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              e.username,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          LevelBadge(level: e.level),
          const SizedBox(width: 16),
          if (by == 'coins') ...[const CoinIcon(size: 16), const SizedBox(width: 4)],
          Text(by == 'coins' ? formatCoins(e.value) : '${e.value}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
        ],
      ),
    );
  }
}
