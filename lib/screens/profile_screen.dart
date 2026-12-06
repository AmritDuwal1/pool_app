import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../models/models.dart';
import '../services/api.dart';
import '../state/providers.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(profileProvider);
    return Scaffold(
      // The rename dialog brings up the keyboard; the page behind it must not
      // squeeze into the space that is left.
      resizeToAvoidBottomInset: false,
      body: AppBackground(
        child: SafeArea(
          child: Column(
            children: [
              const ScreenHeader(title: 'Profile'),
              Expanded(
                child: p == null
                    ? const ErrorView(message: 'Sign-in needed. Check your connection.')
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(width: 270, child: _IdentityPanel(p: p)),
                            const SizedBox(width: 14),
                            Expanded(child: _StatsAndHistory(p: p)),
                          ],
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

class _IdentityPanel extends ConsumerWidget {
  const _IdentityPanel({required this.p});
  final Profile p;

  Future<void> _pickAvatar(BuildContext context, WidgetRef ref) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: GlassPanel(
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                for (final a in avatarKeys)
                  GestureDetector(
                    onTap: () => Navigator.pop(context, a),
                    child: PlayerAvatar(avatar: a, size: 54, ringColor: a == p.avatar ? AppColors.gold : null),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (choice == null || choice == p.avatar) return;
    try {
      await ref.read(authProvider.notifier).updateProfile({'avatar': choice});
    } on ApiException catch (e) {
      if (context.mounted) showToast(context, e.message, error: true);
    }
  }

  Future<void> _rename(BuildContext context, WidgetRef ref) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(initial: p.username),
    );
    if (name == null || name.isEmpty || name == p.username) return;
    try {
      await ref.read(authProvider.notifier).updateProfile({'username': name});
      if (context.mounted) showToast(context, 'Name updated');
    } on ApiException catch (e) {
      if (context.mounted) showToast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GlassPanel(
      padding: const EdgeInsets.all(16),
      child: SingleChildScrollView(
        child: Column(
          children: [
            GestureDetector(
              onTap: () => _pickAvatar(context, ref),
              child: Stack(
                children: [
                  PlayerAvatar(avatar: p.avatar, size: 84, ringColor: AppColors.gold),
                  const Positioned(
                    right: 0,
                    bottom: 0,
                    child: CircleAvatar(radius: 13, backgroundColor: AppColors.panelHi, child: Icon(Icons.edit_rounded, size: 14)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            InkWell(
              onTap: () => _rename(context, ref),
              borderRadius: BorderRadius.circular(8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      p.username,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(Icons.edit_rounded, size: 15, color: AppColors.textDim),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                LevelBadge(level: p.level, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(5),
                    child: LinearProgressIndicator(
                      value: p.levelProgress,
                      minHeight: 8,
                      backgroundColor: AppColors.stroke,
                      color: AppColors.teal,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: Text('${p.xp} / ${p.nextLevelXp} XP', style: const TextStyle(fontSize: 11.5, color: AppColors.textDim)),
            ),
            const SizedBox(height: 14),
            if (p.isGuest) ...[
              const Text(
                "You're playing as a guest. Create an account to keep your coins and cues on any device.",
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textDim, fontSize: 12.5),
              ),
              const SizedBox(height: 10),
              GoldButton(label: 'Create account', compact: true, onPressed: () => context.push('/account')),
            ] else ...[
              Text(p.email, style: const TextStyle(color: AppColors.textDim)),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () => ref.read(authProvider.notifier).logout(),
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: const Text('Sign out'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Owns its text controller, so it is disposed only after the dialog's
/// closing animation has finished using it.
class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.initial});
  final String initial;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _ctl = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Landscape with the keyboard up leaves little height: keep the dialog
    // compact, and let it scroll rather than squash the text field.
    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 12),
      titlePadding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
      actionsPadding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      title: const Text('Change name'),
      content: SizedBox(
        width: 360,
        child: TextField(
          controller: _ctl,
          autofocus: true,
          maxLength: 20,
          textInputAction: TextInputAction.done,
          autocorrect: false,
          enableSuggestions: false,
          decoration: const InputDecoration(hintText: 'Your name', helperText: '3-20 letters, digits or _'),
          onSubmitted: (v) => Navigator.pop(context, v.trim()),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(context, _ctl.text.trim()), child: const Text('Save')),
      ],
    );
  }
}

class _StatsAndHistory extends ConsumerWidget {
  const _StatsAndHistory({required this.p});
  final Profile p;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(historyProvider);
    final stats = [
      ('Rating', '${p.rating}', Icons.trending_up_rounded),
      ('Games', '${p.gamesPlayed}', Icons.sports_esports_rounded),
      ('Win rate', '${(p.winRate * 100).round()}%', Icons.percent_rounded),
      ('Best streak', '${p.bestStreak}', Icons.local_fire_department_rounded),
      ('Balls potted', '${p.ballsPotted}', Icons.circle_rounded),
      ('Coins won', formatCoins(p.coinsWon), Icons.paid_rounded),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (label, value, icon) in stats)
              SizedBox(
                width: 150,
                child: GlassPanel(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    children: [
                      Icon(icon, color: AppColors.goldLight, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(value, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                            Text(label, style: const TextStyle(color: AppColors.textDim, fontSize: 11)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        const Text(
          'RECENT MATCHES',
          style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2, color: AppColors.textDim, fontSize: 12),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: history.when(
            loading: () => const LoadingView(),
            error: (e, _) => ErrorView(message: '$e', onRetry: () => ref.invalidate(historyProvider)),
            data: (items) => items.isEmpty
                ? const Center(
                    child: Text('No matches yet. Your games will show up here.', style: TextStyle(color: AppColors.textDim)),
                  )
                : ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, i) => _HistoryRow(m: items[i]),
                  ),
          ),
        ),
      ],
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.m});
  final MatchSummary m;

  @override
  Widget build(BuildContext context) {
    final net = m.won ? m.prize - m.entryFee : -m.entryFee;
    return GlassPanel(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      radius: 14,
      child: Row(
        children: [
          Container(
            width: 6,
            height: 34,
            decoration: BoxDecoration(color: m.won ? AppColors.success : AppColors.danger, borderRadius: BorderRadius.circular(3)),
          ),
          const SizedBox(width: 10),
          PlayerAvatar(avatar: m.opponentAvatar, size: 34, icon: m.opponentIsBot ? Icons.smart_toy_rounded : null),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${m.won ? 'Won' : 'Lost'} vs ${m.opponentName}', style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(m.tier ?? 'Friendly', style: const TextStyle(color: AppColors.textDim, fontSize: 11.5)),
              ],
            ),
          ),
          if (m.entryFee > 0) ...[
            const CoinIcon(size: 14),
            const SizedBox(width: 4),
            Text(
              '${net >= 0 ? '+' : ''}${formatCoins(net)}',
              style: TextStyle(fontWeight: FontWeight.w800, color: net >= 0 ? AppColors.success : AppColors.danger),
            ),
            const SizedBox(width: 12),
          ],
          if (m.ratingChange != 0)
            Text(
              '${m.won ? '+' : '-'}${m.ratingChange.abs()}',
              style: TextStyle(color: m.won ? AppColors.success : AppColors.danger, fontWeight: FontWeight.w700),
            ),
        ],
      ),
    );
  }
}
