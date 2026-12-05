import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppSettings {
  const AppSettings({this.sound = true, this.haptics = true, this.leftHanded = false, this.aimAssistOffline = true, this.sfxVolume = 0.9});

  final bool sound;
  final bool haptics;

  /// Power bar on the right, aim wheel on the left.
  final bool leftHanded;

  /// Full-length guidelines in offline games regardless of the cue.
  final bool aimAssistOffline;
  final double sfxVolume;

  AppSettings copyWith({bool? sound, bool? haptics, bool? leftHanded, bool? aimAssistOffline, double? sfxVolume}) => AppSettings(
    sound: sound ?? this.sound,
    haptics: haptics ?? this.haptics,
    leftHanded: leftHanded ?? this.leftHanded,
    aimAssistOffline: aimAssistOffline ?? this.aimAssistOffline,
    sfxVolume: sfxVolume ?? this.sfxVolume,
  );
}

/// Overridden in `main()` with the loaded instance.
final sharedPrefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError('override in main'));

class SettingsController extends Notifier<AppSettings> {
  SharedPreferences get _prefs => ref.read(sharedPrefsProvider);

  @override
  AppSettings build() {
    final p = ref.watch(sharedPrefsProvider);
    return AppSettings(
      sound: p.getBool('sound') ?? true,
      haptics: p.getBool('haptics') ?? true,
      leftHanded: p.getBool('leftHanded') ?? false,
      aimAssistOffline: p.getBool('aimAssistOffline') ?? true,
      sfxVolume: p.getDouble('sfxVolume') ?? 0.9,
    );
  }

  void update(AppSettings next) {
    state = next;
    _prefs
      ..setBool('sound', next.sound)
      ..setBool('haptics', next.haptics)
      ..setBool('leftHanded', next.leftHanded)
      ..setBool('aimAssistOffline', next.aimAssistOffline)
      ..setDouble('sfxVolume', next.sfxVolume);
  }
}

final settingsProvider = NotifierProvider<SettingsController, AppSettings>(SettingsController.new);
