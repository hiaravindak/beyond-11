import '../../matches/domain/cricket_match.dart';
import '../../players/domain/player_profile.dart';

/// A single player's verified performance in one published match.
class PlayerMatchPerformance {
  const PlayerMatchPerformance({
    required this.matchId,
    required this.opponent,
    required this.matchDate,
    required this.format,
    required this.overs,
    this.batted = false,
    this.runsScored = 0,
    this.ballsFaced = 0,
    this.fours = 0,
    this.sixes = 0,
    this.isOut = false,
    this.bowled = false,
    this.legalBallsBowled = 0,
    this.maidens = 0,
    this.runsConceded = 0,
    this.wicketsTaken = 0,
    this.catches = 0,
    this.runOuts = 0,
    this.stumpings = 0,
    this.isPotm = false,
  });

  final String matchId;
  final String opponent;
  final DateTime matchDate;
  final MatchFormat format;
  final int overs;

  final bool batted;
  final int runsScored;
  final int ballsFaced;
  final int fours;
  final int sixes;
  final bool isOut;

  final bool bowled;
  final int legalBallsBowled;
  final int maidens;
  final int runsConceded;
  final int wicketsTaken;

  final int catches;
  final int runOuts;
  final int stumpings;
  final bool isPotm;

  double get battingStrikeRate =>
      ballsFaced == 0 ? 0.0 : (runsScored * 100.0) / ballsFaced;

  String get oversBowledString =>
      '${legalBallsBowled ~/ 6}.${legalBallsBowled % 6}';

  double get bowlingEconomy =>
      legalBallsBowled == 0 ? 0.0 : (runsConceded * 6.0) / legalBallsBowled;

  int get allRoundPoints =>
      runsScored + (wicketsTaken * 20) + ((catches + runOuts + stumpings) * 10);
}

/// Complete career statistics aggregated strictly from published match records.
class PlayerCareerStats {
  const PlayerCareerStats({
    required this.player,
    required this.matchesPlayed,
    required this.inningsBatted,
    required this.notOuts,
    required this.totalRuns,
    required this.ballsFaced,
    required this.highestScore,
    required this.highestScoreNotOut,
    required this.fours,
    required this.sixes,
    required this.thirties,
    required this.fifties,
    required this.hundreds,
    required this.matchesBowled,
    required this.legalBallsBowled,
    required this.maidens,
    required this.runsConceded,
    required this.totalWickets,
    required this.bestBowlingWickets,
    required this.bestBowlingRuns,
    required this.threeWicketHauls,
    required this.fiveWicketHauls,
    required this.catches,
    required this.runOuts,
    required this.stumpings,
    required this.potmAwards,
    required this.matchHistory,
  });

  final PlayerProfile player;
  final int matchesPlayed;

  // Batting
  final int inningsBatted;
  final int notOuts;
  final int totalRuns;
  final int ballsFaced;
  final int highestScore;
  final bool highestScoreNotOut;
  final int fours;
  final int sixes;
  final int thirties;
  final int fifties;
  final int hundreds;

  // Bowling
  final int matchesBowled;
  final int legalBallsBowled;
  final int maidens;
  final int runsConceded;
  final int totalWickets;
  final int bestBowlingWickets;
  final int bestBowlingRuns;
  final int threeWicketHauls;
  final int fiveWicketHauls;

  // Fielding & All-Round
  final int catches;
  final int runOuts;
  final int stumpings;
  final int potmAwards;

  final List<PlayerMatchPerformance> matchHistory;

  int get dismissals => (inningsBatted - notOuts).clamp(0, inningsBatted);

  double get battingAverage {
    if (inningsBatted == 0) return 0.0;
    if (dismissals == 0) return totalRuns.toDouble();
    return totalRuns / dismissals;
  }

  double get strikeRate =>
      ballsFaced == 0 ? 0.0 : (totalRuns * 100.0) / ballsFaced;

  String get highestScoreLabel =>
      highestScoreNotOut && highestScore > 0 ? '$highestScore*' : '$highestScore';

  String get oversBowledString =>
      '${legalBallsBowled ~/ 6}.${legalBallsBowled % 6}';

  double get bowlingAverage =>
      totalWickets == 0 ? 0.0 : runsConceded / totalWickets;

  double get economyRate =>
      legalBallsBowled == 0 ? 0.0 : (runsConceded * 6.0) / legalBallsBowled;

  String get bestBowlingLabel =>
      bestBowlingWickets == 0 && bestBowlingRuns == 0 && matchesBowled == 0
          ? '-'
          : '$bestBowlingWickets/$bestBowlingRuns';

  int get totalFieldingDismissals => catches + runOuts + stumpings;

  int get allRoundPoints =>
      totalRuns + (totalWickets * 20) + (totalFieldingDismissals * 10);
}
