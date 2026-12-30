class BatterInningsStats {
  const BatterInningsStats({
    required this.playerId,
    required this.playerName,
    required this.runs,
    required this.balls,
    required this.fours,
    required this.sixes,
    required this.isOut,
    required this.dismissalText,
  });

  final String playerId;
  final String playerName;
  final int runs;
  final int balls;
  final int fours;
  final int sixes;
  final bool isOut;
  final String dismissalText;

  double get strikeRate => balls == 0 ? 0.0 : (runs * 100.0) / balls;
}

class BowlerInningsStats {
  const BowlerInningsStats({
    required this.playerId,
    required this.playerName,
    required this.legalBalls,
    required this.maidens,
    required this.runsConceded,
    required this.wickets,
  });

  final String playerId;
  final String playerName;
  final int legalBalls;
  final int maidens;
  final int runsConceded;
  final int wickets;

  String get oversString => '${legalBalls ~/ 6}.${legalBalls % 6}';

  double get economyRate =>
      legalBalls == 0 ? 0.0 : (runsConceded * 6.0) / legalBalls;
}

class FallOfWicket {
  const FallOfWicket({
    required this.wicketNumber,
    required this.score,
    required this.overString,
    required this.batterName,
    required this.dismissalText,
  });

  final int wicketNumber;
  final int score;
  final String overString;
  final String batterName;
  final String dismissalText;
}

class ExtrasBreakdown {
  const ExtrasBreakdown({
    this.wides = 0,
    this.noBalls = 0,
    this.byes = 0,
    this.legByes = 0,
  });

  final int wides;
  final int noBalls;
  final int byes;
  final int legByes;

  int get total => wides + noBalls + byes + legByes;
}

class InningsComputedState {
  const InningsComputedState({
    required this.inningsNumber,
    required this.battingTeamName,
    required this.bowlingTeamName,
    required this.maxOvers,
    required this.totalRuns,
    required this.wickets,
    required this.legalBalls,
    required this.extras,
    required this.batters,
    required this.bowlers,
    required this.fallOfWickets,
    required this.currentOverBadges,
    this.target,
    this.nextStrikerId,
    this.nextNonStrikerId,
    this.lastBowlerId,
    this.isDeclared = false,
  });

  final int inningsNumber;
  final String battingTeamName;
  final String bowlingTeamName;
  final int maxOvers;
  final int totalRuns;
  final int wickets;
  final int legalBalls;
  final ExtrasBreakdown extras;
  final List<BatterInningsStats> batters;
  final List<BowlerInningsStats> bowlers;
  final List<FallOfWicket> fallOfWickets;
  final List<String> currentOverBadges;
  final int? target;
  final String? nextStrikerId;
  final String? nextNonStrikerId;
  final String? lastBowlerId;
  final bool isDeclared;

  String get oversString => '${legalBalls ~/ 6}.${legalBalls % 6}';

  double get currentRunRate =>
      legalBalls == 0 ? 0.0 : (totalRuns * 6.0) / legalBalls;

  int? get runsRequired =>
      target == null ? null : (target! - totalRuns).clamp(0, 99999);

  int get ballsRemaining => ((maxOvers * 6) - legalBalls).clamp(0, maxOvers * 6);

  double? get requiredRunRate {
    if (target == null) return null;
    final needed = runsRequired!;
    if (needed <= 0) return 0.0;
    if (ballsRemaining <= 0) return 99.99;
    return (needed * 6.0) / ballsRemaining;
  }

  bool get isOverJustCompleted => legalBalls > 0 && legalBalls % 6 == 0;

  bool get isAllOut => wickets >= 10;

  bool get isOversCompleted => legalBalls >= maxOvers * 6;

  bool get isTargetChased => target != null && totalRuns >= target!;

  bool get isCompleted =>
      isDeclared || isAllOut || isOversCompleted || isTargetChased;
}
