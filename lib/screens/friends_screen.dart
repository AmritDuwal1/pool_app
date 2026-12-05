import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/theme.dart';
import '../core/widgets.dart';
import '../services/api.dart';
import '../services/lobby_socket.dart';
import '../services/socket.dart';
import '../state/providers.dart';

/// Private tables: host one and share the code, or join a friend's.
/// Friendly games have no entry fee and don't change your rating.
class FriendsScreen extends ConsumerStatefulWidget {
  const FriendsScreen({super.key});

  @override
  ConsumerState<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends ConsumerState<FriendsScreen> {
  final _code = TextEditingController();
  String? _hostCode;
  bool _creating = false;
  bool _joining = false;
  JsonSocket? _socket;
  StreamSubscription<Map<String, dynamic>>? _sub;
  bool _left = false;

  @override
  void initState() {
    super.initState();
    // The lobby socket tells the host when a friend joins their room.
    final socket = lobbySocket(ref.read(apiProvider));
    _socket = socket;
    _sub = socket.messages.listen((m) {
      if (m['type'] == 'match.found') _go(m['match_id'] as String);
      if (m['type'] == 'hello' && m['active_match'] != null && _hostCode != null) _go(m['active_match'] as String);
    });
    socket.connect();
  }

  @override
  void dispose() {
    _code.dispose();
    _sub?.cancel();
    _socket?.close();
    super.dispose();
  }

  void _go(String matchId) {
    if (_left || !mounted) return;
    _left = true;
    HapticFeedback.mediumImpact();
    context.go('/game/online/$matchId');
  }

  Future<void> _create() async {
    setState(() => _creating = true);
    try {
      final code = await ref.read(apiProvider).createRoom();
      setState(() => _hostCode = code);
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _join() async {
    final code = _code.text.trim().toUpperCase();
    if (code.length < 4) {
      showToast(context, 'Enter the code your friend shared.', error: true);
      return;
    }
    setState(() => _joining = true);
    try {
      final id = await ref.read(apiProvider).joinRoom(code);
      _go(id);
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Column(
            children: [
              const ScreenHeader(title: 'Play a friend'),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: _hostPanel()),
                      const SizedBox(width: 14),
                      Expanded(child: _joinPanel()),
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

  Widget _hostPanel() {
    final code = _hostCode;
    return GlassPanel(
      padding: const EdgeInsets.all(18),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.table_bar_rounded, color: AppColors.goldLight, size: 34),
          const SizedBox(height: 8),
          Text('Host a table', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          const Text(
            'Share the code. The game starts when they join.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textDim),
          ),
          const SizedBox(height: 16),
          if (code == null)
            GoldButton(label: 'Create table', icon: Icons.add_rounded, busy: _creating, onPressed: _create)
          else ...[
            GestureDetector(
              onTap: () {
                Clipboard.setData(ClipboardData(text: code));
                showToast(context, 'Code copied');
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.night,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.gold.withValues(alpha: 0.6)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      code,
                      style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 6, color: AppColors.goldLight),
                    ),
                    const SizedBox(width: 10),
                    const Icon(Icons.copy_rounded, size: 18, color: AppColors.textDim),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.gold)),
                SizedBox(width: 10),
                Text('Waiting for your friend...', style: TextStyle(color: AppColors.textDim)),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _joinPanel() {
    return GlassPanel(
      padding: const EdgeInsets.all(18),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.login_rounded, color: AppColors.goldLight, size: 34),
          const SizedBox(height: 8),
          Text('Join a table', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          const Text(
            'Enter the 6-letter code from your friend.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textDim),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: 220,
            child: TextField(
              controller: _code,
              textAlign: TextAlign.center,
              textCapitalization: TextCapitalization.characters,
              maxLength: 6,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: 5),
              decoration: const InputDecoration(counterText: '', hintText: 'CODE'),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]'))],
              onSubmitted: (_) => _join(),
            ),
          ),
          const SizedBox(height: 14),
          GoldButton(label: 'Join', icon: Icons.arrow_forward_rounded, busy: _joining, onPressed: _join),
        ],
      ),
    );
  }
}
