import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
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
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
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
                              ],
                              const _Heading('About'),
                              ListTile(dense: true, title: const Text(AppConfig.appName), subtitle: Text('Server: ${AppConfig.apiBase}')),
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
