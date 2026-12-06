import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../services/api.dart';
import '../services/audio.dart';
import '../services/session_store.dart';
import 'settings.dart';

final sessionStoreProvider = Provider<SessionStore>((ref) => SessionStore());

final apiProvider = Provider<ApiClient>((ref) => ApiClient(ref.watch(sessionStoreProvider)));

final audioProvider = Provider<AudioService>((ref) {
  final audio = AudioService()..init();
  ref.listen<AppSettings>(settingsProvider, (_, s) {
    audio.enabled = s.sound;
    audio.volume = s.sfxVolume;
  }, fireImmediately: true);
  return audio;
});

// ----------------------------------------------------------------- auth

sealed class AuthState {
  const AuthState();
}

class AuthLoading extends AuthState {
  const AuthLoading();
}

class AuthSignedIn extends AuthState {
  const AuthSignedIn(this.profile);
  final Profile profile;
}

/// The server can't be reached: offline modes still work.
class AuthOffline extends AuthState {
  const AuthOffline(this.message);
  final String message;
}

class AuthController extends Notifier<AuthState> {
  ApiClient get _api => ref.read(apiProvider);
  SessionStore get _store => ref.read(sessionStoreProvider);

  @override
  AuthState build() => const AuthLoading();

  /// Sign in with stored tokens, then stored guest credentials, else create
  /// a new guest account. Never throws.
  Future<void> bootstrap() async {
    if (state is! AuthLoading) state = const AuthLoading();
    try {
      if (await _store.accessToken() != null) {
        try {
          state = AuthSignedIn(await _api.me());
          return;
        } on ApiException catch (e) {
          if (!e.isAuth) rethrow;
          await _store.clearTokens();
        }
      }
      final guest = await _store.guest();
      if (guest != null) {
        try {
          await _applyAuth(await _api.guestLogin(guest.$1, guest.$2));
          return;
        } on ApiException catch (e) {
          if (!e.isAuth) rethrow;
          await _store.clearGuest();
        }
      }
      final created = await _api.createGuest();
      await _store.saveGuest((created['guest_id'] as num).toInt(), created['guest_secret'] as String);
      await _applyAuth(created);
    } on ApiException catch (e) {
      state = AuthOffline(e.message);
    } catch (e) {
      state = AuthOffline('Something went wrong: $e');
    }
  }

  Future<void> _applyAuth(Map<String, dynamic> body) async {
    final tokens = (body['tokens'] as Map).cast<String, dynamic>();
    await _store.saveTokens(access: tokens['access'] as String, refresh: tokens['refresh'] as String?);
    state = AuthSignedIn(Profile.fromJson((body['user'] as Map).cast<String, dynamic>()));
  }

  Future<void> refreshProfile() async {
    try {
      state = AuthSignedIn(await _api.me());
    } on ApiException {
      // keep the current state; screens show their own errors
    }
  }

  void setCoins(int coins) {
    final s = state;
    if (s is AuthSignedIn) state = AuthSignedIn(s.profile.copyWith(coins: coins));
  }

  Future<void> updateProfile(Map<String, dynamic> fields) async {
    state = AuthSignedIn(await _api.updateMe(fields));
  }

  /// Turns the guest account into an email account (keeps progress).
  Future<void> register(String username, String email, String password) async {
    await _applyAuth(await _api.register(username, email, password));
    await _store.clearGuest();
  }

  Future<void> login(String login, String password) async {
    await _applyAuth(await _api.login(login, password));
    await _store.clearGuest();
  }

  /// Deletes the account on the server, forgets it here, and starts over
  /// as a fresh guest.
  Future<void> deleteAccount() async {
    await _api.deleteMe();
    await _store.clearTokens();
    await _store.clearGuest();
    await bootstrap();
  }

  /// Signs out and starts over as a fresh guest.
  Future<void> logout() async {
    await _store.clearTokens();
    await _store.clearGuest();
    await bootstrap();
  }
}

final authProvider = NotifierProvider<AuthController, AuthState>(AuthController.new);

final profileProvider = Provider<Profile?>((ref) {
  final s = ref.watch(authProvider);
  return s is AuthSignedIn ? s.profile : null;
});

final tablesProvider = FutureProvider<List<TableTier>>((ref) {
  ref.watch(profileProvider.select((p) => p?.level));
  return ref.read(apiProvider).tables();
});

final cuesProvider = FutureProvider<List<CueItem>>((ref) {
  ref.watch(profileProvider.select((p) => p?.id));
  return ref.read(apiProvider).cues();
});

final dailyProvider = FutureProvider<DailyStatus>((ref) {
  ref.watch(profileProvider.select((p) => p?.id));
  return ref.read(apiProvider).daily();
});

final historyProvider = FutureProvider<List<MatchSummary>>((ref) => ref.read(apiProvider).history());

/// A match the player can rejoin (e.g. after the app was closed).
final activeMatchProvider = FutureProvider<String?>((ref) async {
  final id = ref.watch(profileProvider.select((p) => p?.id));
  if (id == null) return null;
  return ref.read(apiProvider).activeMatch();
});

final leaderboardProvider = FutureProvider.family<Leaderboard, String>((ref, by) => ref.read(apiProvider).leaderboard(by));
