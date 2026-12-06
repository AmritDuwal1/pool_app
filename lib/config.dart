/// Build-time configuration.
///
/// Point the app at your server with
/// `flutter run --dart-define=API_BASE=https://api.example.com`.
/// Android emulators reach the host machine at `http://10.0.2.2:8000`.
abstract final class AppConfig {
  static const appName = 'CueRift';

  /// The live server. For a local one:
  /// `flutter run --dart-define=API_BASE=http://192.168.1.121:8000`
  static const apiBase = String.fromEnvironment('API_BASE', defaultValue: 'https://cuerift.amritduwal.com.np');

  static const siteBase = 'https://cuerift.amritduwal.com.np';
  static const privacyUrl = '$siteBase/privacy';
  static const supportUrl = '$siteBase/support';

  static String get wsBase => apiBase.replaceFirst(RegExp(r'^http'), 'ws');

  /// Seconds the matchmaking screen waits before suggesting a computer game.
  static const matchmakingPatience = 25;
}
