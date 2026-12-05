import 'ball_set.dart';
import 'constants.dart';
import 'rack.dart';
import 'simulator.dart';
import 'table_geometry.dart';

/// 8-ball rules, mirrored from `backend/game_engine/rules.py` (see
/// `docs/rules.md` for the full text). Shared vectors keep them in sync.

enum Group { solids, stripes }

extension GroupX on Group {
  String get wire => this == Group.solids ? 'solids' : 'stripes';
  Group get other => this == Group.solids ? Group.stripes : Group.solids;
  Set<int> get balls => this == Group.solids ? solids : stripes;
  String get label => this == Group.solids ? 'Solids' : 'Stripes';
  static Group? parse(Object? s) => switch (s) {
    'solids' => Group.solids,
    'stripes' => Group.stripes,
    _ => null,
  };
}

const Set<int> solids = {1, 2, 3, 4, 5, 6, 7};
const Set<int> stripes = {9, 10, 11, 12, 13, 14, 15};

Group? groupOf(int ball) => solids.contains(ball) ? Group.solids : (stripes.contains(ball) ? Group.stripes : null);

enum Phase { breakShot, play, over }

extension PhaseX on Phase {
  String get wire => switch (this) {
    Phase.breakShot => 'break',
    Phase.play => 'play',
    Phase.over => 'over',
  };
  static Phase parse(String s) => switch (s) {
    'break' => Phase.breakShot,
    'over' => Phase.over,
    _ => Phase.play,
  };
}

abstract final class Foul {
  static const scratch = 'scratch';
  static const noHit = 'no_hit';
  static const wrongBall = 'wrong_ball';
  static const noRail = 'no_rail';
  static const illegalBreak = 'illegal_break';
  static const timeout = 'timeout';

  static String describe(String code) => switch (code) {
    scratch => 'Scratch: the cue ball was pocketed',
    noHit => 'Foul: no ball was hit',
    wrongBall => 'Foul: wrong ball hit first',
    noRail => 'Foul: no ball reached a cushion',
    illegalBreak => 'Illegal break: re-rack',
    timeout => 'Time ran out',
    _ => 'Foul',
  };
}

abstract final class EndReason {
  static const eightPotted = 'eight_potted';
  static const eightEarly = 'eight_early';
  static const eightFoul = 'eight_foul';
  static const eightWrongPocket = 'eight_wrong_pocket';
  static const forfeit = 'forfeit';
  static const disconnect = 'disconnect';

  static String describe(String? code) => switch (code) {
    eightPotted => 'Potted the 8-ball',
    eightEarly => '8-ball potted too early',
    eightFoul => '8-ball potted on a foul',
    eightWrongPocket => '8-ball went in the wrong pocket',
    forfeit => 'Opponent resigned',
    disconnect => 'Opponent left the game',
    _ => '',
  };
}

class RulesState {
  RulesState({
    this.current = 0,
    List<Group?>? groups,
    this.phase = Phase.breakShot,
    this.ballInHand = true,
    this.kitchenOnly = true,
    this.winner,
    this.endReason,
    this.shotNumber = 0,
  }) : groups = groups ?? [null, null];

  int current;
  final List<Group?> groups;
  Phase phase;
  bool ballInHand;
  bool kitchenOnly;
  int? winner;
  String? endReason;
  int shotNumber;

  bool get openTable => groups[0] == null;
  bool get isOver => phase == Phase.over;

  RulesState copy() => RulesState(
    current: current,
    groups: List.of(groups),
    phase: phase,
    ballInHand: ballInHand,
    kitchenOnly: kitchenOnly,
    winner: winner,
    endReason: endReason,
    shotNumber: shotNumber,
  );

  Map<String, dynamic> toJson() => {
    'current': current,
    'groups': [for (final g in groups) g?.wire],
    'phase': phase.wire,
    'ball_in_hand': ballInHand,
    'kitchen_only': kitchenOnly,
    'winner': winner,
    'end_reason': endReason,
    'shot_number': shotNumber,
  };

  factory RulesState.fromJson(Map<String, dynamic> j) => RulesState(
    current: (j['current'] as num).toInt(),
    groups: [for (final g in j['groups'] as List) GroupX.parse(g)],
    phase: PhaseX.parse(j['phase'] as String),
    ballInHand: j['ball_in_hand'] as bool,
    kitchenOnly: j['kitchen_only'] as bool,
    winner: (j['winner'] as num?)?.toInt(),
    endReason: j['end_reason'] as String?,
    shotNumber: (j['shot_number'] as num?)?.toInt() ?? 0,
  );
}

class ShotOutcome {
  ShotOutcome({
    this.foul,
    List<int>? pocketed,
    this.cuePocketed = false,
    this.firstHit,
    this.groupsAssigned = false,
    this.continues = false,
    List<int>? respotted,
    this.rerack = false,
    this.winner,
    this.endReason,
  }) : pocketed = pocketed ?? [],
       respotted = respotted ?? [];

  String? foul;
  final List<int> pocketed;
  bool cuePocketed;
  int? firstHit;
  bool groupsAssigned;
  bool continues;
  List<int> respotted;
  bool rerack;
  int? winner;
  String? endReason;

  Map<String, dynamic> toJson() => {
    'foul': foul,
    'pocketed': pocketed,
    'cue_pocketed': cuePocketed,
    'first_hit': firstHit,
    'groups_assigned': groupsAssigned,
    'continues': continues,
    'respotted': respotted,
    'rerack': rerack,
    'winner': winner,
    'end_reason': endReason,
  };

  factory ShotOutcome.fromJson(Map<String, dynamic> j) => ShotOutcome(
    foul: j['foul'] as String?,
    pocketed: [for (final b in (j['pocketed'] as List? ?? const [])) (b as num).toInt()],
    cuePocketed: j['cue_pocketed'] as bool? ?? false,
    firstHit: (j['first_hit'] as num?)?.toInt(),
    groupsAssigned: j['groups_assigned'] as bool? ?? false,
    continues: j['continues'] as bool? ?? false,
    respotted: [for (final b in (j['respotted'] as List? ?? const [])) (b as num).toInt()],
    rerack: j['rerack'] as bool? ?? false,
    winner: (j['winner'] as num?)?.toInt(),
    endReason: j['end_reason'] as String?,
  );
}

class EventSummary {
  int? firstHit;
  int firstHitIndex = -1;
  final List<(int, int)> pocketed = [];
  bool railAfterHit = false;
  final Set<int> railedObjects = {};

  bool get cuePocketed => pocketed.any((p) => p.$1 == cueBall);
  List<int> get objectPocketed => [
    for (final p in pocketed)
      if (p.$1 != cueBall) p.$1,
  ];
  int? pocketOf(int ball) {
    for (final p in pocketed) {
      if (p.$1 == ball) return p.$2;
    }
    return null;
  }
}

EventSummary summarize(List<SimEvent> events) {
  final s = EventSummary();
  for (var idx = 0; idx < events.length; idx++) {
    final ev = events[idx];
    switch (ev.kind) {
      case SimEventKind.hit:
        if (s.firstHit == null && (ev.a == cueBall || ev.b == cueBall)) {
          s.firstHit = ev.a == cueBall ? ev.b : ev.a;
          s.firstHitIndex = idx;
        }
      case SimEventKind.rail:
        if (ev.a != cueBall) s.railedObjects.add(ev.a);
        if (s.firstHitIndex >= 0) s.railAfterHit = true;
      case SimEventKind.pocket:
        s.pocketed.add((ev.a, ev.b));
    }
  }
  return s;
}

bool isOnEight(RulesState state, int player, Set<int> activeIds) {
  final g = state.groups[player];
  if (g == null) {
    return !activeIds.any((b) => solids.contains(b) || stripes.contains(b));
  }
  return !g.balls.any(activeIds.contains);
}

Set<int> legalTargets(RulesState state, int player, Set<int> activeIds) {
  if (isOnEight(state, player, activeIds)) return {eightBall};
  final g = state.groups[player];
  if (g == null) return {...solids, ...stripes};
  return {...g.balls};
}

/// Applies the rules to a simulated shot. [after] is the ball state after the
/// simulation and is modified when the 8 must be spotted.
(RulesState, ShotOutcome) evaluateShot(
  RulesState state,
  Set<int> beforeActive,
  List<SimEvent> events,
  BallSet after, {
  int? calledPocket,
  TableGeometry? table,
}) {
  final s = state.copy();
  s.shotNumber += 1;
  final shooter = s.current;
  final opp = 1 - shooter;
  final ev = summarize(events);
  final out = ShotOutcome(pocketed: ev.objectPocketed, cuePocketed: ev.cuePocketed, firstHit: ev.firstHit);

  if (s.phase == Phase.breakShot) return _evaluateBreak(s, ev, out, after, table);

  final targets = legalTargets(state, shooter, beforeActive);
  final onEight = targets.length == 1 && targets.contains(eightBall);

  String? foul;
  if (ev.cuePocketed) {
    foul = Foul.scratch;
  } else if (ev.firstHit == null) {
    foul = Foul.noHit;
  } else if (!targets.contains(ev.firstHit)) {
    foul = Foul.wrongBall;
  } else if (ev.pocketed.isEmpty && !ev.railAfterHit) {
    foul = Foul.noRail;
  }
  out.foul = foul;

  if (out.pocketed.contains(eightBall)) {
    s.phase = Phase.over;
    if (!onEight) {
      s.winner = opp;
      s.endReason = EndReason.eightEarly;
    } else if (foul != null) {
      s.winner = opp;
      s.endReason = EndReason.eightFoul;
    } else if (calledPocket == null || ev.pocketOf(eightBall) != calledPocket) {
      s.winner = opp;
      s.endReason = EndReason.eightWrongPocket;
    } else {
      s.winner = shooter;
      s.endReason = EndReason.eightPotted;
    }
    s.ballInHand = false;
    s.kitchenOnly = false;
    out.winner = s.winner;
    out.endReason = s.endReason;
    return (s, out);
  }

  if (s.openTable && foul == null) {
    final objs = [
      for (final b in out.pocketed)
        if (b != eightBall) b,
    ];
    if (objs.isNotEmpty) {
      final g = groupOf(objs.first)!;
      s.groups[shooter] = g;
      s.groups[opp] = g.other;
      out.groupsAssigned = true;
    }
  }

  if (foul != null) {
    s.current = opp;
    s.ballInHand = true;
    s.kitchenOnly = false;
    out.continues = false;
    return (s, out);
  }

  final mine = s.groups[shooter];
  final continues = mine != null && out.pocketed.any(mine.balls.contains);
  out.continues = continues;
  if (!continues) s.current = opp;
  s.ballInHand = false;
  s.kitchenOnly = false;
  return (s, out);
}

(RulesState, ShotOutcome) _evaluateBreak(RulesState s, EventSummary ev, ShotOutcome out, BallSet after, TableGeometry? table) {
  final opp = 1 - s.current;
  String? foul;
  if (ev.cuePocketed) {
    foul = Foul.scratch;
  } else if (ev.firstHit == null) {
    foul = Foul.noHit;
  }
  final legal = out.pocketed.isNotEmpty || ev.railedObjects.length >= 4;

  if (foul == null && !legal) {
    out.foul = Foul.illegalBreak;
    out.rerack = true;
    s.current = opp;
    s.phase = Phase.breakShot;
    s.ballInHand = true;
    s.kitchenOnly = true;
    return (s, out);
  }

  if (out.pocketed.contains(eightBall)) {
    spotBall(after, eightBall, table: table);
    out.respotted = [eightBall];
  }

  s.phase = Phase.play;
  out.foul = foul;
  if (foul != null) {
    s.current = opp;
    s.ballInHand = true;
    s.kitchenOnly = true;
    out.continues = false;
    return (s, out);
  }
  out.continues = out.pocketed.isNotEmpty;
  if (!out.continues) s.current = opp;
  s.ballInHand = false;
  s.kitchenOnly = false;
  return (s, out);
}

(RulesState, ShotOutcome) applyTimeout(RulesState state) {
  final s = state.copy();
  s.shotNumber += 1;
  s.current = 1 - s.current;
  s.ballInHand = true;
  s.kitchenOnly = s.phase == Phase.breakShot;
  return (s, ShotOutcome(foul: Foul.timeout));
}

RulesState applyForfeit(RulesState state, int loser, [String reason = EndReason.forfeit]) {
  final s = state.copy();
  s.phase = Phase.over;
  s.winner = 1 - loser;
  s.endReason = reason;
  s.ballInHand = false;
  s.kitchenOnly = false;
  return s;
}

bool validateCuePlacement(BallSet balls, double x, double y, bool kitchenOnly, {TableGeometry? table}) {
  final t = table ?? TableGeometry.standard;
  if (x.isNaN || y.isNaN) return false;
  if (!t.isInsidePlayArea(x, y)) return false;
  if (kitchenOnly && x > t.headStringX) return false;
  return !balls.overlapsAny(x, y, ignore: cueBall);
}
