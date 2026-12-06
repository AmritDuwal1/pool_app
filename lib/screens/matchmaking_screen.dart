import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../game/widgets/hud.dart' show BotTag;
import '../models/models.dart';
import '../services/lobby_socket.dart';
import '../services/socket.dart';
import '../state/providers.dart';

/// Waits in the ranked queue for one table tier.
class MatchmakingScreen extends ConsumerStatefulWidget {
  const MatchmakingScreen({super.key, required this.tierSlug});
  final String tierSlug;

  @override
  ConsumerState<MatchmakingScreen> createState() => _MatchmakingScreenState();
}

class _MatchmakingScreenState extends ConsumerState<MatchmakingScreen> {
  JsonSocket? _socket;
  StreamSubscription<Map<String, dynamic>>? _sub;
  StreamSubscription<SocketStatus>? _statusSub;
  Timer? _clock;
  Timer? _shuffle;
  int _seconds = 0;
  int _avatar = 0;
  String _status = 'Connecting...';
  // Seconds after which the server seats a CueRift bot (null: it won't).
  double? _botAfter;
  bool _botFound = false;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) => setState(() => _seconds++));
    _shuffle = Timer.periodic(const Duration(milliseconds: 160), (_) => setState(() => _avatar = (_avatar + 1) % avatarKeys.length));
    _connect();
  }

  Future<void> _connect() async {
    final socket = lobbySocket(ref.read(apiProvider));
    _socket = socket;
    _sub = socket.messages.listen(_onMessage);
    _statusSub = socket.status.listen((s) {
      if (!mounted) return;
      if (s == SocketStatus.reconnecting) setState(() => _status = 'Reconnecting...');
      if (s == SocketStatus.failed) _fail("Couldn't connect to matchmaking.");
    });
    await socket.connect();
  }

  void _onMessage(Map<String, dynamic> m) {
    if (!mounted) return;
    switch (m['type']) {
      case 'hello':
        final active = m['active_match'] as String?;
        if (active != null) {
          _go(active);
        } else {
          _socket?.send({'type': 'queue.join', 'tier': widget.tierSlug});
        }
      case 'queue.joined':
        setState(() {
          _status = 'Finding an opponent...';
          _botAfter = (m['bot_after'] as num?)?.toDouble();
        });
      case 'match.found':
        HapticFeedback.mediumImpact();
        final matchId = m['match_id'] as String;
        if (m['bot'] == true) {
          // Say so before the table opens: the bot is never passed off as a person.
          setState(() {
            _botFound = true;
            _status = 'No players free. Matched with a CueRift bot';
          });
          Future.delayed(const Duration(milliseconds: 1600), () {
            if (mounted) _go(matchId);
          });
        } else {
          setState(() => _status = 'Opponent found!');
          _go(matchId);
        }
      case 'error':
        _fail((m['message'] as String?) ?? 'Matchmaking failed.');
    }
  }

  void _go(String matchId) {
    if (_leaving) return;
    _leaving = true;
    ref.invalidate(activeMatchProvider);
    ref.read(authProvider.notifier).refreshProfile();
    context.go('/game/online/$matchId');
  }

  void _fail(String message) {
    if (_leaving || !mounted) return;
    _leaving = true;
    showToast(context, message, error: true);
    _leave();
  }

  /// Back to wherever we came from; the lobby when this screen replaced the
  /// stack (e.g. "New match" from a result).
  void _leave() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/lobby');
    }
  }

  void _cancel() {
    _leaving = true;
    _socket?.send({'type': 'queue.leave'});
    _leave();
  }

  @override
  void dispose() {
    _clock?.cancel();
    _shuffle?.cancel();
    _sub?.cancel();
    _statusSub?.cancel();
    _socket?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(profileProvider);
    final tiers = ref.watch(tablesProvider).value ?? const <TableTier>[];
    final tier = tiers.where((t) => t.slug == widget.tierSlug).firstOrNull;
    // With a server bot coming, the offline fallback button is not needed.
    final patience = _botAfter == null && _seconds >= AppConfig.matchmakingPatience;
    final botSoon = _botAfter != null && !_botFound && _seconds >= (_botAfter! * 0.5).ceil();
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (tier != null)
                  Text(
                    tier.name.toUpperCase(),
                    style: const TextStyle(letterSpacing: 3, fontWeight: FontWeight.w900, color: AppColors.textDim),
                  ),
                const SizedBox(height: 14),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _Seat(avatar: me?.avatar ?? 'a1', name: me?.username ?? 'You', level: me?.level ?? 1),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 28),
                      child: Text(
                        'VS',
                        style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: AppColors.gold),
                      ),
                    ),
                    _botFound
                        ? const _Seat(avatar: 'a8', name: 'CueRift Bot', level: null, bot: true)
                        : _Seat(avatar: avatarKeys[_avatar], name: '?', level: null, searching: true),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  _status,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                if (botSoon)
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text(
                      'If nobody joins soon, a CueRift bot will take the seat.',
                      style: TextStyle(color: AppColors.textDim, fontSize: 12.5),
                    ),
                  ),
                const SizedBox(height: 4),
                Text(
                  formatCountdown(Duration(seconds: _seconds)),
                  style: const TextStyle(color: AppColors.textDim),
                ),
                if (tier != null) ...[
                  const SizedBox(height: 10),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Entry ', style: TextStyle(color: AppColors.textDim)),
                      const CoinIcon(size: 15),
                      Text(' ${formatCoinsFull(tier.entryFee)}   ', style: const TextStyle(fontWeight: FontWeight.w800)),
                      const Text('Prize ', style: TextStyle(color: AppColors.textDim)),
                      const CoinIcon(size: 15),
                      Text(
                        ' ${formatCoinsFull(tier.prize)}',
                        style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.goldLight),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 18),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!_botFound) GhostButton(label: 'Cancel', icon: Icons.close_rounded, onPressed: _cancel),
                    if (patience) ...[
                      const SizedBox(width: 12),
                      GoldButton(
                        label: 'Play the computer',
                        compact: true,
                        icon: Icons.smart_toy_rounded,
                        onPressed: () {
                          _leaving = true;
                          context.go('/game/ai/hustler');
                        },
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Seat extends StatelessWidget {
  const _Seat({required this.avatar, required this.name, required this.level, this.searching = false, this.bot = false});
  final String avatar;
  final String name;
  final int? level;
  final bool searching;
  final bool bot;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            PlayerAvatar(
              avatar: avatar,
              size: 92,
              ringColor: searching ? AppColors.stroke : AppColors.gold,
              dimmed: searching,
              icon: bot ? Icons.smart_toy_rounded : null,
            ),
            if (searching)
              const SizedBox(width: 100, height: 100, child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.gold)),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            if (level != null) ...[const SizedBox(width: 6), LevelBadge(level: level!)],
            if (bot) ...[const SizedBox(width: 6), const BotTag()],
          ],
        ),
      ],
    );
  }
}
