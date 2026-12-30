import 'player_career_stats.dart';

enum LeaderboardCategory {
  highestRuns(
    'Highest Run Scorer',
    'No minimum qualification',
  ),
  bestBattingAverage(
    'Highest Batting Average',
    'Min. 2 innings & 20 balls faced',
  ),
  highestStrikeRate(
    'Highest Strike Rate',
    'Min. 20 balls faced',
  ),
  mostFours(
    'Most Fours',
    'No minimum qualification',
  ),
  mostSixes(
    'Most Sixes',
    'No minimum qualification',
  ),
  mostWickets(
    'Most Wickets',
    'No minimum qualification',
  ),
  bestBowlingAverage(
    'Best Bowling Average',
    'Min. 2 wickets taken',
  ),
  bestEconomy(
    'Best Economy Rate',
    'Min. 2 overs (12 legal balls) bowled',
  ),
  mostPotm(
    'Most POTM Awards',
    'No minimum qualification',
  ),
  bestAllRounder(
    'Best All-Rounder',
    'Min. 1 match • Pts = Runs + 20×Wkts + 10×Fielding',
  );

  const LeaderboardCategory(this.title, this.qualificationNote);
  final String title;
  final String qualificationNote;
}

class LeaderboardEntry {
  const LeaderboardEntry({
    required this.stats,
    required this.displayValue,
    required this.subtitle,
  });

  final PlayerCareerStats stats;
  final String displayValue;
  final String subtitle;
}

abstract final class LeaderboardEngine {
  static List<LeaderboardEntry> rank(
    List<PlayerCareerStats> allStats,
    LeaderboardCategory category,
  ) {
    final qualified = allStats.where((s) => _qualifies(s, category)).toList();

    qualified.sort((a, b) {
      return switch (category) {
        LeaderboardCategory.highestRuns => b.totalRuns.compareTo(a.totalRuns),
        LeaderboardCategory.bestBattingAverage =>
          b.battingAverage.compareTo(a.battingAverage),
        LeaderboardCategory.highestStrikeRate =>
          b.strikeRate.compareTo(a.strikeRate),
        LeaderboardCategory.mostFours => b.fours.compareTo(a.fours),
        LeaderboardCategory.mostSixes => b.sixes.compareTo(a.sixes),
        LeaderboardCategory.mostWickets =>
          b.totalWickets.compareTo(a.totalWickets),
        LeaderboardCategory.bestBowlingAverage =>
          a.bowlingAverage.compareTo(b.bowlingAverage),
        LeaderboardCategory.bestEconomy =>
          a.economyRate.compareTo(b.economyRate),
        LeaderboardCategory.mostPotm => b.potmAwards.compareTo(a.potmAwards),
        LeaderboardCategory.bestAllRounder =>
          b.allRoundPoints.compareTo(a.allRoundPoints),
      };
    });

    return qualified.map((s) {
      final (value, sub) = switch (category) {
        LeaderboardCategory.highestRuns => (
            '${s.totalRuns}',
            '${s.inningsBatted} Inn • SR ${s.strikeRate.toStringAsFixed(1)}',
          ),
        LeaderboardCategory.bestBattingAverage => (
            s.battingAverage.toStringAsFixed(2),
            '${s.totalRuns} Runs • HS ${s.highestScoreLabel}',
          ),
        LeaderboardCategory.highestStrikeRate => (
            s.strikeRate.toStringAsFixed(1),
            '${s.totalRuns} Runs (${s.ballsFaced}b)',
          ),
        LeaderboardCategory.mostFours => (
            '${s.fours}',
            '${s.totalRuns} Runs • ${s.inningsBatted} Inn',
          ),
        LeaderboardCategory.mostSixes => (
            '${s.sixes}',
            '${s.totalRuns} Runs • ${s.inningsBatted} Inn',
          ),
        LeaderboardCategory.mostWickets => (
            '${s.totalWickets}',
            '${s.oversBowledString} Ov • Best ${s.bestBowlingLabel}',
          ),
        LeaderboardCategory.bestBowlingAverage => (
            s.bowlingAverage.toStringAsFixed(2),
            '${s.totalWickets} Wkts • Econ ${s.economyRate.toStringAsFixed(2)}',
          ),
        LeaderboardCategory.bestEconomy => (
            s.economyRate.toStringAsFixed(2),
            '${s.oversBowledString} Ov • ${s.totalWickets} Wkts',
          ),
        LeaderboardCategory.mostPotm => (
            '${s.potmAwards}',
            '${s.matchesPlayed} Matches',
          ),
        LeaderboardCategory.bestAllRounder => (
            '${s.allRoundPoints} pts',
            '${s.totalRuns}R • ${s.totalWickets}W • ${s.totalFieldingDismissals}F',
          ),
      };

      return LeaderboardEntry(stats: s, displayValue: value, subtitle: sub);
    }).toList();
  }

  static bool _qualifies(PlayerCareerStats s, LeaderboardCategory category) {
    return switch (category) {
      LeaderboardCategory.highestRuns => s.totalRuns > 0,
      LeaderboardCategory.bestBattingAverage =>
        s.inningsBatted >= 2 && s.ballsFaced >= 20,
      LeaderboardCategory.highestStrikeRate => s.ballsFaced >= 20,
      LeaderboardCategory.mostFours => s.fours > 0,
      LeaderboardCategory.mostSixes => s.sixes > 0,
      LeaderboardCategory.mostWickets => s.totalWickets > 0,
      LeaderboardCategory.bestBowlingAverage => s.totalWickets >= 2,
      LeaderboardCategory.bestEconomy => s.legalBallsBowled >= 12,
      LeaderboardCategory.mostPotm => s.potmAwards > 0,
      LeaderboardCategory.bestAllRounder =>
        s.matchesPlayed >= 1 && s.allRoundPoints > 0,
    };
  }
}
