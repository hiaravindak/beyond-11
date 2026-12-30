import 'package:beyond_11/features/matches/domain/cricket_match.dart';
import 'package:beyond_11/features/players/domain/player_profile.dart';
import 'package:beyond_11/features/scoring/domain/delivery_event.dart';
import 'package:beyond_11/features/statistics/domain/leaderboard_engine.dart';
import 'package:beyond_11/features/statistics/domain/statistics_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const ak = PlayerProfile(
    id: 'ak',
    fullName: 'AK',
    jerseyName: 'AK',
    jerseyNumber: 33,
    primaryRole: 'All-Rounder',
    battingStyle: 'Right Handed',
    bowlingStyle: 'Right-arm Medium',
    battingPosition: 'No. 4',
  );

  const rohit = PlayerProfile(
    id: 'p2',
    fullName: 'Rohit',
    jerseyName: 'ROHIT',
    jerseyNumber: 10,
    primaryRole: 'Batter',
    battingStyle: 'Right Handed',
    bowlingStyle: 'Right-arm Offbreak',
    battingPosition: 'Opener',
  );

  DeliveryEvent ball(
    String matchId,
    int seq, {
    required String strikerId,
    required String strikerName,
    required String bowlerId,
    required String bowlerName,
    int runs = 0,
    bool isWicket = false,
    DismissalType? dismissalType,
    String? fielderName,
  }) {
    return DeliveryEvent(
      id: DeliveryEvent.buildId(matchId, 1, seq),
      matchId: matchId,
      inningsNumber: 1,
      sequenceNumber: seq,
      strikerId: strikerId,
      strikerName: strikerName,
      nonStrikerId: 'other',
      nonStrikerName: 'Other',
      bowlerId: bowlerId,
      bowlerName: bowlerName,
      runsOffBat: runs,
      isWicket: isWicket,
      dismissalType: dismissalType,
      dismissedBatterId: isWicket ? strikerId : null,
      fielderName: fielderName,
      createdAt: DateTime(2026, 12, 29),
    );
  }

  test('StatisticsEngine aggregates completed matches and excludes cancelled/live', () {
    final completedMatch = CricketMatch(
      id: 'm1',
      title: 'Cup',
      opponent: 'Titans',
      venue: 'Ground',
      matchDate: DateTime(2026, 12, 20),
      format: MatchFormat.overs20,
      overs: 20,
      status: MatchStatus.completed,
      playerOfTheMatchId: 'ak',
    );
    final cancelledMatch = CricketMatch(
      id: 'm2',
      title: 'Friendly',
      opponent: 'Lions',
      venue: 'Ground',
      matchDate: DateTime(2026, 12, 25),
      format: MatchFormat.overs10,
      overs: 10,
      status: MatchStatus.cancelled,
    );

    final m1Deliveries = [
      // AK hits 36 off 10 balls (not out)
      for (int i = 1; i <= 6; i++)
        ball('m1', i, strikerId: 'ak', strikerName: 'AK', bowlerId: 'opp_b', bowlerName: 'Opp', runs: 6),
      // Duplicate delivery ID should be ignored
      ball('m1', 1, strikerId: 'ak', strikerName: 'AK', bowlerId: 'opp_b', bowlerName: 'Opp', runs: 6),
      // AK bowls 12 balls, concedes 10, takes 2 wickets (1 caught by Rohit)
      for (int i = 7; i <= 16; i++)
        ball('m1', i, strikerId: 'opp_1', strikerName: 'Opp1', bowlerId: 'ak', bowlerName: 'AK', runs: 1),
      ball(
        'm1',
        17,
        strikerId: 'opp_1',
        strikerName: 'Opp1',
        bowlerId: 'ak',
        bowlerName: 'AK',
        isWicket: true,
        dismissalType: DismissalType.caught,
        fielderName: 'Rohit',
      ),
      ball(
        'm1',
        18,
        strikerId: 'opp_2',
        strikerName: 'Opp2',
        bowlerId: 'ak',
        bowlerName: 'AK',
        isWicket: true,
        dismissalType: DismissalType.bowled,
      ),
    ];

    final stats = StatisticsEngine.computeCareerStatsForSquad(
      squad: const [ak, rohit],
      matches: [completedMatch, cancelledMatch],
      deliveriesByMatch: {
        'm1': m1Deliveries,
        'm2': [
          ball('m2', 1, strikerId: 'ak', strikerName: 'AK', bowlerId: 'opp', bowlerName: 'Opp', runs: 50),
        ],
      },
    );

    final akStats = stats.firstWhere((s) => s.player.id == 'ak');
    expect(akStats.matchesPlayed, 1);
    expect(akStats.totalRuns, 36);
    expect(akStats.sixes, 6);
    expect(akStats.thirties, 1);
    expect(akStats.notOuts, 1);
    expect(akStats.totalWickets, 2);
    expect(akStats.oversBowledString, '2.0');
    expect(akStats.economyRate, closeTo(5.0, 0.01));
    expect(akStats.bowlingAverage, closeTo(5.0, 0.01));
    expect(akStats.potmAwards, 1);

    final rohitStats = stats.firstWhere((s) => s.player.id == 'p2');
    expect(rohitStats.catches, 1);
  });

  test('LeaderboardEngine enforces qualification rules and ranks accurately', () {
    final m1 = CricketMatch(
      id: 'm1',
      title: 'Cup',
      opponent: 'Titans',
      venue: 'Ground',
      matchDate: DateTime(2026, 12, 20),
      format: MatchFormat.overs20,
      overs: 20,
      status: MatchStatus.completed,
      playerOfTheMatchId: 'ak',
    );
    final m2 = CricketMatch(
      id: 'm2',
      title: 'Cup 2',
      opponent: 'Kings',
      venue: 'Ground',
      matchDate: DateTime(2027, 1, 5),
      format: MatchFormat.overs20,
      overs: 20,
      status: MatchStatus.completed,
    );

    // AK bats in 2 innings with >= 20 balls; Rohit bats in 1 innings with 5 balls.
    final m1Balls = [
      for (int i = 1; i <= 15; i++)
        ball('m1', i, strikerId: 'ak', strikerName: 'AK', bowlerId: 'b', bowlerName: 'B', runs: 4),
      for (int i = 16; i <= 20; i++)
        ball('m1', i, strikerId: 'p2', strikerName: 'Rohit', bowlerId: 'b', bowlerName: 'B', runs: 6),
    ];
    final m2Balls = [
      for (int i = 1; i <= 10; i++)
        ball('m2', i, strikerId: 'ak', strikerName: 'AK', bowlerId: 'b', bowlerName: 'B', runs: 2),
    ];

    final allStats = StatisticsEngine.computeCareerStatsForSquad(
      squad: const [ak, rohit],
      matches: [m1, m2],
      deliveriesByMatch: {'m1': m1Balls, 'm2': m2Balls},
    );

    final runLeaders =
        LeaderboardEngine.rank(allStats, LeaderboardCategory.highestRuns);
    expect(runLeaders.first.stats.player.id, 'ak');

    // Only AK qualifies for Highest Batting Average (min 2 inn & 20 balls)
    final avgLeaders = LeaderboardEngine.rank(
      allStats,
      LeaderboardCategory.bestBattingAverage,
    );
    expect(avgLeaders.map((e) => e.stats.player.id), ['ak']);

    // Season filter 2027 only includes m2
    final season2027 = StatisticsEngine.computeCareerStatsForSquad(
      squad: const [ak, rohit],
      matches: [m1, m2],
      deliveriesByMatch: {'m1': m1Balls, 'm2': m2Balls},
      seasonYear: 2027,
    );
    expect(
      season2027.firstWhere((s) => s.player.id == 'ak').totalRuns,
      20,
    );
  });
}
