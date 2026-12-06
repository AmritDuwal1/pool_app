import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../engine/engine.dart';
import '../models/models.dart';

enum GameKind { vsAi, passAndPlay, practice, online }

/// Everything a route needs to open a table.
class GameLaunch {
  const GameLaunch.vsAi(this.aiLevel) : kind = GameKind.vsAi, matchId = null;
  const GameLaunch.passAndPlay() : kind = GameKind.passAndPlay, aiLevel = null, matchId = null;
  const GameLaunch.practice() : kind = GameKind.practice, aiLevel = null, matchId = null;
  const GameLaunch.online(String this.matchId) : kind = GameKind.online, aiLevel = null;

  final GameKind kind;
  final AiLevel? aiLevel;
  final String? matchId;
}

/// Who sits in a seat.
class SeatInfo {
  const SeatInfo({
    required this.name,
    required this.avatar,
    this.level = 1,
    this.cue = CueDesign.house,
    this.cueName = 'House cue',
    this.mods = const CueModifiers(),
    this.aimStat = 0,
    this.timeBonus = 0,
    this.isAi = false,
    this.rating,
    this.userId,
  });

  final String name;
  final String avatar;
  final int level;
  final CueDesign cue;
  final String cueName;
  final CueModifiers mods;

  /// 0..10: length of the guideline in online games.
  final int aimStat;
  final double timeBonus;
  final bool isAi;
  final int? rating;
  final int? userId;

  factory SeatInfo.fromProfile(Profile p) => SeatInfo(
    name: p.username,
    avatar: p.avatar,
    level: p.level,
    cue: p.equippedCue?.design ?? CueDesign.house,
    cueName: p.equippedCue?.name ?? 'House cue',
    mods: p.equippedCue?.modifiers ?? const CueModifiers(),
    aimStat: p.equippedCue?.aim ?? 0,
    rating: p.rating,
    userId: p.id,
  );

  /// From a player snapshot in the server's match state.
  factory SeatInfo.fromServer(Map<String, dynamic> j) {
    final cue = (j['cue'] as Map?)?.cast<String, dynamic>() ?? const {};
    return SeatInfo(
      name: (j['username'] as String?) ?? 'Player',
      avatar: (j['avatar'] as String?) ?? 'a1',
      level: (j['level'] as num?)?.toInt() ?? 1,
      cue: CueDesign.fromJson((cue['design'] as Map?)?.cast<String, dynamic>()),
      cueName: (cue['name'] as String?) ?? 'House cue',
      mods: CueModifiers.fromJson(cue),
      aimStat: (cue['aim'] as num?)?.toInt() ?? 0,
      timeBonus: (cue['time_bonus'] as num?)?.toDouble() ?? 0,
      rating: (j['rating'] as num?)?.toInt(),
      userId: (j['id'] as num?)?.toInt(),
      isAi: j['is_bot'] == true,
    );
  }

  static const computer = {
    'Rookie': SeatInfo(name: 'Rookie Bot', avatar: 'a8', level: 3, isAi: true),
    'Hustler': SeatInfo(
      name: 'Hustler Bot',
      avatar: 'a4',
      level: 9,
      isAi: true,
      cue: CueDesign(shaft: Color(0xFFE9D6B0), butt: Color(0xFF7A2E1B), accent: Color(0xFFF08A3C), pattern: 'flame'),
    ),
    'Shark': SeatInfo(
      name: 'Shark Bot',
      avatar: 'a11',
      level: 18,
      isAi: true,
      cue: CueDesign(shaft: Color(0xFFDCD3C0), butt: Color(0xFF14161C), accent: Color(0xFF7FD1FF), pattern: 'carbon'),
    ),
  };
}

class TableTheme {
  const TableTheme({required this.cloth, required this.accent, this.name = ''});
  final Color cloth;
  final Color accent;
  final String name;

  static const lounge = TableTheme(cloth: Color(0xFF1D6B57), accent: AppColors.gold, name: 'The Lounge');

  factory TableTheme.fromServer(Map<String, dynamic>? tier) => tier == null
      ? const TableTheme(cloth: Color(0xFF235D86), accent: Color(0xFF9FD3FF), name: 'Friendly table')
      : TableTheme(
          cloth: AppColors.fromHex(tier['cloth'] as String?),
          accent: AppColors.fromHex(tier['accent'] as String?, AppColors.gold),
          name: (tier['name'] as String?) ?? '',
        );

  @override
  bool operator ==(Object other) => other is TableTheme && other.cloth == cloth && other.accent == accent;

  @override
  int get hashCode => Object.hash(cloth, accent);
}

enum GamePhase { loading, aiming, shooting, waiting, over }

enum BannerTone { info, good, bad }

class GameBanner {
  GameBanner(this.text, {this.sub, this.tone = BannerTone.info}) : id = _next++;
  static int _next = 0;
  final String text;
  final String? sub;
  final BannerTone tone;
  final int id;
}

class GameResult {
  const GameResult({
    required this.winner,
    required this.reason,
    this.youWon,
    this.prize = 0,
    this.entryFee = 0,
    this.ratingChange = 0,
    this.xp = 0,
  });

  final int winner;
  final String reason;

  /// Null when both seats are local (pass & play).
  final bool? youWon;
  final int prize;
  final int entryFee;
  final int ratingChange;
  final int xp;
}

class Emote {
  const Emote(this.id, this.label, this.icon);
  final String id;
  final String label;
  final IconData icon;

  static const all = [
    Emote('nice_shot', 'Nice shot!', Icons.thumb_up_alt_rounded),
    Emote('well_played', 'Well played', Icons.emoji_events_rounded),
    Emote('wow', 'Wow!', Icons.auto_awesome_rounded),
    Emote('lucky', 'Lucky!', Icons.casino_rounded),
    Emote('oops', 'Oops', Icons.sentiment_dissatisfied_rounded),
    Emote('hurry', 'Hurry up!', Icons.hourglass_bottom_rounded),
    Emote('thanks', 'Thanks', Icons.favorite_rounded),
    Emote('good_game', 'Good game', Icons.handshake_rounded),
  ];

  static Emote? byId(String id) {
    for (final e in all) {
      if (e.id == id) return e;
    }
    return null;
  }
}

/// Ball colours (index = ball number; stripes reuse 1-7).
const ballColors = <Color>[
  Color(0xFFF7F4EA), // cue
  Color(0xFFF2B705), // 1 yellow
  Color(0xFF1846B8), // 2 blue
  Color(0xFFD3212C), // 3 red
  Color(0xFF55278C), // 4 purple
  Color(0xFFF2671F), // 5 orange
  Color(0xFF0E8A47), // 6 green
  Color(0xFF7D1E1E), // 7 maroon
  Color(0xFF15151A), // 8 black
];

Color ballColor(int id) => id <= 8 ? ballColors[id] : ballColors[id - 8];
bool isStripe(int id) => id >= 9;
