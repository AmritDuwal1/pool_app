import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../game/widgets/dialogs.dart' show confirmDialog;
import '../services/api.dart' show ApiException;
import '../services/audio.dart';
import '../state/providers.dart';
import '../state/settings.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final ctl = ref.read(settingsProvider.notifier);
    final p = ref.watch(profileProvider);
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Column(
            children: [
              const ScreenHeader(title: 'Settings'),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: GlassPanel(
                          child: ListView(
                            shrinkWrap: true,
                            children: [
                              const _Heading('Game'),
                              SwitchListTile(
                                value: s.sound,
                                onChanged: (v) => ctl.update(s.copyWith(sound: v)),
                                title: const Text('Sound effects'),
                              ),
                              ListTile(
                                title: const Text('Volume'),
                                subtitle: Slider(
                                  value: s.sfxVolume,
                                  onChanged: s.sound ? (v) => ctl.update(s.copyWith(sfxVolume: v)) : null,
                                  onChangeEnd: (_) => ref.read(audioProvider).play(Sfx.ballHit),
                                  activeColor: AppColors.gold,
                                ),
                              ),
                              SwitchListTile(
                                value: s.haptics,
                                onChanged: (v) => ctl.update(s.copyWith(haptics: v)),
                                title: const Text('Vibration'),
                              ),
                              SwitchListTile(
                                value: s.leftHanded,
                                onChanged: (v) => ctl.update(s.copyWith(leftHanded: v)),
                                title: const Text('Left-handed controls'),
                                subtitle: const Text('Power bar on the right'),
                              ),
                              SwitchListTile(
                                value: s.aimAssistOffline,
                                onChanged: (v) => ctl.update(s.copyWith(aimAssistOffline: v)),
                                title: const Text('Long guidelines offline'),
                                subtitle: const Text('Online, guideline length depends on your cue'),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: GlassPanel(
                          child: ListView(
                            shrinkWrap: true,
                            children: [
                              const _Heading('Account'),
                              if (p == null)
                                const ListTile(title: Text('Offline'), subtitle: Text("The game server can't be reached."))
                              else ...[
                                ListTile(
                                  leading: PlayerAvatar(avatar: p.avatar, size: 38),
                                  title: Text(p.username),
                                  subtitle: Text(p.isGuest ? 'Guest account' : p.email),
                                ),
                                if (p.isGuest)
                                  ListTile(
                                    leading: const Icon(Icons.verified_user_rounded, color: AppColors.goldLight),
                                    title: const Text('Create account / sign in'),
                                    subtitle: const Text('Keep your progress on any device'),
                                    onTap: () => context.push('/account'),
                                  )
                                else
                                  ListTile(
                                    leading: const Icon(Icons.logout_rounded, color: AppColors.textDim),
                                    title: const Text('Sign out'),
                                    onTap: () async {
                                      await ref.read(authProvider.notifier).logout();
                                      if (context.mounted) showToast(context, 'Signed out');
                                    },
                                  ),
                                ListTile(
                                  leading: const Icon(Icons.delete_forever_rounded, color: AppColors.danger),
                                  title: const Text('Delete account', style: TextStyle(color: AppColors.danger)),
                                  subtitle: const Text('Permanently erase this account and its data'),
                                  onTap: () => _deleteAccount(context, ref, p.isGuest),
                                ),
                              ],
                              const _Heading('About'),
                              ListTile(dense: true, title: const Text(AppConfig.appName), subtitle: Text('Server: ${AppConfig.apiBase}')),
                              ListTile(
                                dense: true,
                                leading: const Icon(Icons.privacy_tip_outlined, color: AppColors.textDim),
                                title: const Text('Privacy policy'),
                                onTap: () => _open(AppConfig.privacyUrl),
                              ),
                              ListTile(
                                dense: true,
                                leading: const Icon(Icons.help_outline_rounded, color: AppColors.textDim),
                                title: const Text('Support'),
                                onTap: () => _open(AppConfig.supportUrl),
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

Future<void> _open(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

Future<void> _deleteAccount(BuildContext context, WidgetRef ref, bool guest) async {
  final ok = await confirmDialog(
    context,
    title: 'Delete your account?',
    message:
        'This permanently erases your account: your name${guest ? '' : ', email'}, coins, cues, rating and stats. '
        'If you are in a match, you concede it. This cannot be undone.',
    confirm: 'Delete forever',
  );
  if (!ok || !context.mounted) return;
  try {
    await ref.read(authProvider.notifier).deleteAccount();
    if (context.mounted) showToast(context, 'Your account was deleted');
  } on ApiException catch (e) {
    if (context.mounted) showToast(context, e.message, error: true);
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
    child: Text(
      text.toUpperCase(),
      style: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2, color: AppColors.textDim, fontSize: 11.5),
    ),
  );
}
