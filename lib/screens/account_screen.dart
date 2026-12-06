import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/theme.dart';
import '../core/widgets.dart';
import '../services/api.dart';
import '../state/providers.dart';

/// Upgrade the guest account (keeps all progress) or sign in to another.
class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  final _regName = TextEditingController();
  final _regEmail = TextEditingController();
  final _regPass = TextEditingController();
  final _login = TextEditingController();
  final _loginPass = TextEditingController();
  bool _registering = false;
  bool _signingIn = false;

  @override
  void initState() {
    super.initState();
    final p = ref.read(profileProvider);
    if (p != null && p.isGuest) _regName.text = p.username;
  }

  @override
  void dispose() {
    for (final c in [_regName, _regEmail, _regPass, _login, _loginPass]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _register() async {
    setState(() => _registering = true);
    try {
      await ref.read(authProvider.notifier).register(_regName.text.trim(), _regEmail.text.trim(), _regPass.text);
      if (!mounted) return;
      showToast(context, 'Account created. Your progress is safe.');
      context.canPop() ? context.pop() : context.go('/profile');
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _registering = false);
    }
  }

  Future<void> _signIn() async {
    setState(() => _signingIn = true);
    try {
      await ref.read(authProvider.notifier).login(_login.text.trim(), _loginPass.text);
      if (!mounted) return;
      showToast(context, 'Welcome back!');
      context.go('/lobby');
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _signingIn = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Column(
            children: [
              const ScreenHeader(title: 'Account'),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: GlassPanel(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text('Create account', style: Theme.of(context).textTheme.titleMedium),
                              const SizedBox(height: 4),
                              const Text(
                                'Your coins, cues and stats come with you.',
                                style: TextStyle(color: AppColors.textDim, fontSize: 12.5),
                              ),
                              const SizedBox(height: 14),
                              TextField(
                                controller: _regName,
                                decoration: const InputDecoration(labelText: 'Player name'),
                                textInputAction: TextInputAction.next,
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: _regEmail,
                                decoration: const InputDecoration(labelText: 'Email'),
                                keyboardType: TextInputType.emailAddress,
                                autofillHints: const [AutofillHints.email],
                                textInputAction: TextInputAction.next,
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: _regPass,
                                decoration: const InputDecoration(labelText: 'Password (8+ characters)'),
                                obscureText: true,
                                autofillHints: const [AutofillHints.newPassword],
                                onSubmitted: (_) => _register(),
                              ),
                              const SizedBox(height: 16),
                              Center(
                                child: GoldButton(label: 'Create account', busy: _registering, onPressed: _register),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: GlassPanel(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text('Sign in', style: Theme.of(context).textTheme.titleMedium),
                              const SizedBox(height: 4),
                              const Text(
                                'Already have an account? Your guest progress here is not merged.',
                                style: TextStyle(color: AppColors.textDim, fontSize: 12.5),
                              ),
                              const SizedBox(height: 14),
                              TextField(
                                controller: _login,
                                decoration: const InputDecoration(labelText: 'Name or email'),
                                autofillHints: const [AutofillHints.username],
                                textInputAction: TextInputAction.next,
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: _loginPass,
                                decoration: const InputDecoration(labelText: 'Password'),
                                obscureText: true,
                                autofillHints: const [AutofillHints.password],
                                onSubmitted: (_) => _signIn(),
                              ),
                              const SizedBox(height: 16),
                              Center(
                                child: GoldButton(label: 'Sign in', busy: _signingIn, onPressed: _signIn),
                              ),
                            ],
                          ),
                        ),
                      ),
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
