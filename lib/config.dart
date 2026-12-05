/// Build-time configuration.
///
/// Point the app at your server with
/// `flutter run --dart-define=API_BASE=https://api.example.com`.
/// Android emulators reach the host machine at `http://10.0.2.2:8000`.
abstract final class AppConfig {
  static const appName = 'Velvet Break';
  // static const apiBase = String.fromEnvironment('API_BASE', defaultValue: 'http://localhost:8000');
  static const apiBase = String.fromEnvironment('API_BASE', defaultValue: 'http://192.168.1.121:8000');

  static String get wsBase => apiBase.replaceFirst(RegExp(r'^http'), 'ws');

  /// Seconds the matchmaking screen waits before suggesting a computer game.
  static const matchmakingPatience = 25;
}
