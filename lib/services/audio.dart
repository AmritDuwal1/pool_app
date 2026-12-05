import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

enum Sfx { ballHit, cushion, pocket, cueStrike, tap, win, lose, turn, coins }

/// Low-latency sound effects. Each effect has a small pool of players so
/// rapid collisions can overlap. Failures are swallowed: sound is optional.
class AudioService {
  final Map<Sfx, AudioPool> _pools = {};
  bool enabled = true;
  double volume = 0.9;
  bool _initStarted = false;

  static const _files = {
    Sfx.ballHit: ('sounds/ball_hit.wav', 6),
    Sfx.cushion: ('sounds/cushion.wav', 4),
    Sfx.pocket: ('sounds/pocket.wav', 3),
    Sfx.cueStrike: ('sounds/cue_strike.wav', 2),
    Sfx.tap: ('sounds/tap.wav', 2),
    Sfx.win: ('sounds/win.wav', 1),
    Sfx.lose: ('sounds/lose.wav', 1),
    Sfx.turn: ('sounds/turn.wav', 1),
    Sfx.coins: ('sounds/coins.wav', 1),
  };

  /// Game sound effects: they mix with the player's own music, honour the
  /// iOS silent switch and never take audio focus on Android.
  static final _context = AudioContext(
    iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
    android: const AudioContextAndroid(
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.game,
      audioFocus: AndroidAudioFocus.none,
    ),
  );

  Future<void> init() async {
    if (_initStarted) return;
    _initStarted = true;
    try {
      await AudioPlayer.global.setAudioContext(_context);
    } catch (e) {
      debugPrint('Audio context not applied: $e');
    }
    for (final entry in _files.entries) {
      try {
        _pools[entry.key] = await AudioPool.create(
          source: AssetSource(entry.value.$1),
          maxPlayers: entry.value.$2,
          playerMode: PlayerMode.lowLatency,
        );
      } catch (e) {
        debugPrint('Sound ${entry.value.$1} unavailable: $e');
      }
    }
  }

  /// [intensity] 0..1 scales the volume (e.g. impact speed).
  void play(Sfx sfx, {double intensity = 1}) {
    if (!enabled) return;
    final pool = _pools[sfx];
    if (pool == null) return;
    final v = (volume * intensity).clamp(0.0, 1.0);
    if (v < 0.02) return;
    unawaited(pool.start(volume: v).then((_) {}, onError: (_) {}));
  }
}
