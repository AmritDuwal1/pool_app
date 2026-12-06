import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'config.dart';
import 'core/brand.dart';
import 'core/theme.dart';
import 'engine/engine.dart';
import 'game/game_models.dart';
import 'game/game_screen.dart';
import 'screens/account_screen.dart';
import 'screens/friends_screen.dart';
import 'screens/leaderboard_screen.dart';
import 'screens/lobby_screen.dart';
import 'screens/matchmaking_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/shop_screen.dart';
import 'screens/splash_screen.dart';

CustomTransitionPage<void> _fade(GoRouterState state, Widget child) => CustomTransitionPage<void>(
  key: state.pageKey,
  child: child,
  transitionDuration: const Duration(milliseconds: 220),
  reverseTransitionDuration: const Duration(milliseconds: 180),
  transitionsBuilder: (context, animation, secondary, child) => FadeTransition(
    opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
    child: child,
  ),
);

GoRoute _route(String path, Widget Function(GoRouterState s) build) =>
    GoRoute(path: path, pageBuilder: (context, state) => _fade(state, build(state)));

AiLevel _level(String? name) => AiLevel.all.firstWhere((l) => l.name.toLowerCase() == name, orElse: () => AiLevel.hustler);

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: '/',
    routes: [
      _route('/', (_) => const SplashScreen()),
      _route('/lobby', (_) => const LobbyScreen()),
      _route('/matchmaking/:tier', (s) => MatchmakingScreen(tierSlug: s.pathParameters['tier']!)),
      _route('/friends', (_) => const FriendsScreen()),
      _route('/shop', (_) => const ShopScreen()),
      _route('/profile', (_) => const ProfileScreen()),
      _route('/leaderboard', (_) => const LeaderboardScreen()),
      _route('/settings', (_) => const SettingsScreen()),
      _route('/account', (_) => const AccountScreen()),
      _route('/game/ai/:level', (s) => GameScreen(launch: GameLaunch.vsAi(_level(s.pathParameters['level'])))),
      _route('/game/local', (_) => const GameScreen(launch: GameLaunch.passAndPlay())),
      _route('/game/practice', (_) => const GameScreen(launch: GameLaunch.practice())),
      _route('/game/online/:id', (s) => GameScreen(launch: GameLaunch.online(s.pathParameters['id']!))),
    ],
    errorPageBuilder: (context, state) => _fade(state, const LobbyScreen()),
  );
  ref.onDispose(router.dispose);
  return router;
});

class CueRiftApp extends ConsumerWidget {
  const CueRiftApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      routerConfig: ref.watch(routerProvider),
      // Phones lock the app to landscape; a browser can't, so ask instead.
      builder: kIsWeb ? (context, child) => _LandscapeOnly(child: child!) : null,
    );
  }
}

class _LandscapeOnly extends StatelessWidget {
  const _LandscapeOnly({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    if (size.width >= size.height || size.width >= 700) return child;
    return Material(
      color: AppColors.ink,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BrandMark(size: 88),
              const SizedBox(height: 28),
              const Icon(Icons.screen_rotation_rounded, size: 40, color: AppColors.goldLight),
              const SizedBox(height: 14),
              Text(
                'Turn your phone sideways',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 6),
              const Text(
                'CueRift plays in landscape.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textDim),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
