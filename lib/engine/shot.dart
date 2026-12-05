import 'constants.dart';

/// Parameters of one cue strike (the wire format of a shot).
class ShotParams {
  const ShotParams({
    required this.dirX,
    required this.dirY,
    required this.power,
    this.spinX = 0.0,
    this.spinY = 0.0,
    this.cueX,
    this.cueY,
    this.calledPocket,
  });

  /// Aim direction (need not be normalised).
  final double dirX, dirY;

  /// 0..1 fraction of the cue's maximum speed.
  final double power;

  /// Tip offset in the unit disc: +x = right english, +y = top spin.
  final double spinX, spinY;

  /// Cue-ball placement when shooting with ball in hand.
  final double? cueX, cueY;

  /// Pocket nominated for the 8-ball.
  final int? calledPocket;

  ShotParams quantized() => ShotParams(
    dirX: quantize(dirX),
    dirY: quantize(dirY),
    power: quantize(power),
    spinX: quantize(spinX),
    spinY: quantize(spinY),
    cueX: cueX == null ? null : quantize(cueX!),
    cueY: cueY == null ? null : quantize(cueY!),
    calledPocket: calledPocket,
  );

  ShotParams copyWith({double? cueX, double? cueY, int? calledPocket}) => ShotParams(
    dirX: dirX,
    dirY: dirY,
    power: power,
    spinX: spinX,
    spinY: spinY,
    cueX: cueX ?? this.cueX,
    cueY: cueY ?? this.cueY,
    calledPocket: calledPocket ?? this.calledPocket,
  );

  Map<String, dynamic> toJson() => {
    'dir': [dirX, dirY],
    'power': power,
    'spin': [spinX, spinY],
    if (cueX != null && cueY != null) 'cue': [cueX, cueY],
    if (calledPocket != null) 'pocket': calledPocket,
  };

  factory ShotParams.fromJson(Map<String, dynamic> json) {
    final d = (json['dir'] as List).cast<num>();
    final s = ((json['spin'] as List?) ?? const [0.0, 0.0]).cast<num>();
    final cue = (json['cue'] as List?)?.cast<num>();
    return ShotParams(
      dirX: d[0].toDouble(),
      dirY: d[1].toDouble(),
      power: (json['power'] as num).toDouble(),
      spinX: s[0].toDouble(),
      spinY: s[1].toDouble(),
      cueX: cue?[0].toDouble(),
      cueY: cue?[1].toDouble(),
      calledPocket: (json['pocket'] as num?)?.toInt(),
    );
  }
}

/// Per-player cue modifiers, sent by the server in the match state.
class CueModifiers {
  const CueModifiers({this.powerMult = 1.0, this.tipOffset = baseTipOffset});
  final double powerMult;
  final double tipOffset;

  factory CueModifiers.fromJson(Map<String, dynamic>? json) => json == null
      ? const CueModifiers()
      : CueModifiers(
          powerMult: (json['power_mult'] as num?)?.toDouble() ?? 1.0,
          tipOffset: (json['tip_offset'] as num?)?.toDouble() ?? baseTipOffset,
        );
}
