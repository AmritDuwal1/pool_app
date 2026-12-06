import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../engine/engine.dart';

/// Visual design of a cue (colours + butt pattern), from the server catalog.
class CueDesign {
  const CueDesign({
    this.shaft = const Color(0xFFE8D3A9),
    this.butt = const Color(0xFF5B3A21),
    this.accent = const Color(0xFFC9A227),
    this.pattern = 'rings',
  });

  final Color shaft;
  final Color butt;
  final Color accent;
  final String pattern;

  static const house = CueDesign();

  factory CueDesign.fromJson(Map<String, dynamic>? j) {
    if (j == null || j.isEmpty) return house;
    return CueDesign(
      shaft: AppColors.fromHex(j['shaft'] as String?, house.shaft),
      butt: AppColors.fromHex(j['butt'] as String?, house.butt),
      accent: AppColors.fromHex(j['accent'] as String?, house.accent),
      pattern: (j['pattern'] as String?) ?? 'plain',
    );
  }
}

class CueItem {
  CueItem({
    required this.slug,
    required this.name,
    required this.description,
    required this.price,
    required this.minLevel,
    required this.power,
    required this.aim,
    required this.spin,
    required this.time,
    required this.design,
    required this.modifiers,
    required this.timeBonus,
    this.owned,
    this.equipped,
  });

  final String slug;
  final String name;
  final String description;
  final int price;
  final int minLevel;
  final int power, aim, spin, time;
  final CueDesign design;
  final CueModifiers modifiers;
  final double timeBonus;
  final bool? owned;
  final bool? equipped;

  factory CueItem.fromJson(Map<String, dynamic> j) {
    final mods = (j['modifiers'] as Map?)?.cast<String, dynamic>();
    return CueItem(
      slug: j['slug'] as String,
      name: j['name'] as String,
      description: (j['description'] as String?) ?? '',
      price: (j['price'] as num).toInt(),
      minLevel: (j['min_level'] as num).toInt(),
      power: (j['power'] as num).toInt(),
      aim: (j['aim'] as num).toInt(),
      spin: (j['spin'] as num).toInt(),
      time: (j['time'] as num).toInt(),
      design: CueDesign.fromJson((j['design'] as Map?)?.cast<String, dynamic>()),
      modifiers: CueModifiers.fromJson(mods),
      timeBonus: (mods?['time_bonus'] as num?)?.toDouble() ?? 0,
      owned: j['owned'] as bool?,
      equipped: j['equipped'] as bool?,
    );
  }
}

class Profile {
  Profile({
    required this.id,
    required this.username,
    required this.email,
    required this.isGuest,
    required this.avatar,
    required this.country,
    required this.coins,
    required this.xp,
    required this.level,
    required this.levelXp,
    required this.nextLevelXp,
    required this.rating,
    required this.gamesPlayed,
    required this.gamesWon,
    required this.winRate,
    required this.winStreak,
    required this.bestStreak,
    required this.ballsPotted,
    required this.coinsWon,
    required this.equippedCue,
  });

  final int id;
  final String username;
  final String email;
  final bool isGuest;
  final String avatar;
  final String country;
  final int coins;
  final int xp;
  final int level;
  final int levelXp;
  final int nextLevelXp;
  final int rating;
  final int gamesPlayed;
  final int gamesWon;
  final double winRate;
  final int winStreak;
  final int bestStreak;
  final int ballsPotted;
  final int coinsWon;
  final CueItem? equippedCue;

  double get levelProgress {
    final span = nextLevelXp - levelXp;
    return span <= 0 ? 0 : ((xp - levelXp) / span).clamp(0.0, 1.0);
  }

  Profile copyWith({int? coins}) => Profile(
    id: id,
    username: username,
    email: email,
    isGuest: isGuest,
    avatar: avatar,
    country: country,
    coins: coins ?? this.coins,
    xp: xp,
    level: level,
    levelXp: levelXp,
    nextLevelXp: nextLevelXp,
    rating: rating,
    gamesPlayed: gamesPlayed,
    gamesWon: gamesWon,
    winRate: winRate,
    winStreak: winStreak,
    bestStreak: bestStreak,
    ballsPotted: ballsPotted,
    coinsWon: coinsWon,
    equippedCue: equippedCue,
  );

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
    id: (j['id'] as num).toInt(),
    username: j['username'] as String,
    email: (j['email'] as String?) ?? '',
    isGuest: j['is_guest'] as bool? ?? false,
    avatar: (j['avatar'] as String?) ?? 'a1',
    country: (j['country'] as String?) ?? '',
    coins: (j['coins'] as num).toInt(),
    xp: (j['xp'] as num).toInt(),
    level: (j['level'] as num).toInt(),
    levelXp: (j['level_xp'] as num?)?.toInt() ?? 0,
    nextLevelXp: (j['next_level_xp'] as num?)?.toInt() ?? 100,
    rating: (j['rating'] as num).toInt(),
    gamesPlayed: (j['games_played'] as num).toInt(),
    gamesWon: (j['games_won'] as num).toInt(),
    winRate: (j['win_rate'] as num?)?.toDouble() ?? 0,
    winStreak: (j['win_streak'] as num?)?.toInt() ?? 0,
    bestStreak: (j['best_streak'] as num?)?.toInt() ?? 0,
    ballsPotted: (j['balls_potted'] as num?)?.toInt() ?? 0,
    coinsWon: (j['coins_won'] as num?)?.toInt() ?? 0,
    equippedCue: j['equipped_cue'] == null ? null : CueItem.fromJson((j['equipped_cue'] as Map).cast<String, dynamic>()),
  );
}

class TableTier {
  TableTier({
    required this.slug,
    required this.name,
    required this.tagline,
    required this.entryFee,
    required this.prize,
    required this.minLevel,
    required this.cloth,
    required this.accent,
    required this.locked,
  });

  final String slug;
  final String name;
  final String tagline;
  final int entryFee;
  final int prize;
  final int minLevel;
  final Color cloth;
  final Color accent;
  final bool locked;

  factory TableTier.fromJson(Map<String, dynamic> j) => TableTier(
    slug: j['slug'] as String,
    name: j['name'] as String,
    tagline: (j['tagline'] as String?) ?? '',
    entryFee: (j['entry_fee'] as num).toInt(),
    prize: (j['prize'] as num).toInt(),
    minLevel: (j['min_level'] as num).toInt(),
    cloth: AppColors.fromHex(j['cloth'] as String?),
    accent: AppColors.fromHex(j['accent'] as String?, AppColors.gold),
    locked: j['locked'] as bool? ?? false,
  );
}

class DailyStatus {
  DailyStatus({required this.available, required this.streak, required this.reward, required this.nextClaimAt, required this.rewards});
  final bool available;
  final int streak;
  final int reward;
  final DateTime? nextClaimAt;
  final List<int> rewards;

  factory DailyStatus.fromJson(Map<String, dynamic> j) => DailyStatus(
    available: j['available'] as bool,
    streak: (j['streak'] as num).toInt(),
    reward: (j['reward'] as num).toInt(),
    nextClaimAt: j['next_claim_at'] == null ? null : DateTime.parse(j['next_claim_at'] as String),
    rewards: [for (final r in (j['rewards'] as List? ?? const [])) (r as num).toInt()],
  );
}

class MatchSummary {
  MatchSummary({
    required this.id,
    required this.tier,
    required this.opponentName,
    required this.opponentAvatar,
    this.opponentIsBot = false,
    required this.won,
    required this.endReason,
    required this.prize,
    required this.entryFee,
    required this.ratingChange,
    required this.finishedAt,
  });

  final String id;
  final String? tier;
  final String opponentName;
  final String opponentAvatar;
  final bool opponentIsBot;
  final bool won;
  final String endReason;
  final int prize;
  final int entryFee;
  final int ratingChange;
  final DateTime? finishedAt;

  factory MatchSummary.fromJson(Map<String, dynamic> j) {
    final opp = (j['opponent'] as Map).cast<String, dynamic>();
    return MatchSummary(
      id: j['id'] as String,
      tier: j['tier'] as String?,
      opponentName: (opp['username'] as String?) ?? 'Player',
      opponentAvatar: (opp['avatar'] as String?) ?? 'a1',
      opponentIsBot: opp['is_bot'] == true,
      won: j['won'] as bool,
      endReason: (j['end_reason'] as String?) ?? '',
      prize: (j['prize'] as num?)?.toInt() ?? 0,
      entryFee: (j['entry_fee'] as num?)?.toInt() ?? 0,
      ratingChange: (j['rating_change'] as num?)?.toInt() ?? 0,
      finishedAt: j['finished_at'] == null ? null : DateTime.tryParse(j['finished_at'] as String),
    );
  }
}

class LeaderboardEntry {
  LeaderboardEntry({
    required this.rank,
    required this.value,
    required this.username,
    required this.avatar,
    required this.level,
    required this.id,
  });
  final int rank;
  final int value;
  final String username;
  final String avatar;
  final int level;
  final int id;

  factory LeaderboardEntry.fromJson(Map<String, dynamic> j) {
    final p = (j['player'] as Map).cast<String, dynamic>();
    return LeaderboardEntry(
      rank: (j['rank'] as num).toInt(),
      value: (j['value'] as num).toInt(),
      username: p['username'] as String,
      avatar: (p['avatar'] as String?) ?? 'a1',
      level: (p['level'] as num?)?.toInt() ?? 1,
      id: (p['id'] as num).toInt(),
    );
  }
}

class Leaderboard {
  Leaderboard({required this.by, required this.entries, this.myRank, this.myValue});
  final String by;
  final List<LeaderboardEntry> entries;
  final int? myRank;
  final int? myValue;

  factory Leaderboard.fromJson(Map<String, dynamic> j) {
    final me = (j['me'] as Map?)?.cast<String, dynamic>();
    return Leaderboard(
      by: j['by'] as String,
      entries: [for (final e in j['entries'] as List) LeaderboardEntry.fromJson((e as Map).cast<String, dynamic>())],
      myRank: (me?['rank'] as num?)?.toInt(),
      myValue: (me?['value'] as num?)?.toInt(),
    );
  }
}
