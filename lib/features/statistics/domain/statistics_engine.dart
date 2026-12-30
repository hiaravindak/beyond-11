import '../../matches/domain/cricket_match.dart';
import '../../players/domain/player_profile.dart';
import '../../scoring/domain/delivery_event.dart';
import '../../scoring/domain/scoring_engine.dart';
import 'player_career_stats.dart';

/// Computes verified career and match-level statistics from published matches.
///
/// Only matches with [MatchStatus.completed] are included; unpublished or
/// cancelled matches are strictly excluded.
abstract final class StatisticsEngine {
  static List<PlayerCareerStats> computeCareerStatsForSquad({
    required List<PlayerProfile> squad,
    required List<CricketMatch> matches,
    required Map<String, List<DeliveryEvent>> deliveriesByMatch,
    int? seasonYear,
    MatchFormat? formatFilter,
  }) {
    final completedMatches = matches.where((m) {
      if (m.status != MatchStatus.completed) return false;
      if (seasonYear != null && m.matchDate.year != seasonYear) return false;
      if (formatFilter != null && m.format != formatFilter) return false;
      return true;
    }).toList()
      ..sort((a, b) => b.matchDate.compareTo(a.matchDate));

    final perfsByPlayer = <String, List<PlayerMatchPerformance>>{
      for (final p in squad) p.id: [],
    };

    final seenMatchIds = <String>{};
    for (final match in completedMatches) {
      if (!seenMatchIds.add(match.id)) continue;

      final rawEvents = deliveriesByMatch[match.id] ?? const [];
      // Deduplicate deliveries by ID to prevent double-counting.
      final uniqueById = <String, DeliveryEvent>{};
      for (final e in rawEvents) {
        uniqueById[e.id] = e;
      }
      final events = uniqueById.values.toList();

      final inn1Events = events.where((e) => e.inningsNumber == 1).toList();
      final inn2Events = events.where((e) => e.inningsNumber == 2).toList();

      final inn1 = ScoringEngine.computeInnings(
        inningsNumber: 1,
        battingTeamName: 'Innings 1',
        bowlingTeamName: 'Bowling 1',
        maxOvers: match.overs,
        events: inn1Events,
      );
      final inn2 = ScoringEngine.computeInnings(
        inningsNumber: 2,
        battingTeamName: 'Innings 2',
        bowlingTeamName: 'Bowling 2',
        maxOvers: match.overs,
        events: inn2Events,
      );

      final allBatters = [...inn1.batters, ...inn2.batters];
      final allBowlers = [...inn1.bowlers, ...inn2.bowlers];

      for (final player in squad) {
        final bat = allBatters.where((b) => b.playerId == player.id).firstOrNull;
        final bowl = allBowlers.where((b) => b.playerId == player.id).firstOrNull;

        int catches = 0;
        int runOuts = 0;
        int stumpings = 0;
        for (final e in events) {
          if (!e.isWicket) continue;
          bool isFielder = false;
          if (e.fielderId != null && e.fielderId!.isNotEmpty) {
            isFielder = e.fielderId == player.id;
          } else {
            final fielder = e.fielderName?.trim().toLowerCase();
            if (fielder != null && fielder.isNotEmpty) {
              isFielder = fielder == player.fullName.toLowerCase() ||
                  fielder == player.jerseyName.toLowerCase();
            }
          }
          if (!isFielder) continue;

          switch (e.dismissalType) {
            case DismissalType.caught:
              catches += 1;
            case DismissalType.runOut:
              runOuts += 1;
            case DismissalType.stumped:
              stumpings += 1;
            default:
              break;
          }
        }

        final isPotm = match.playerOfTheMatchId == player.id;
        final participated =
            bat != null || bowl != null || catches > 0 || runOuts > 0 || stumpings > 0 || isPotm;

        if (!participated) continue;

        perfsByPlayer[player.id]!.add(
          PlayerMatchPerformance(
            matchId: match.id,
            opponent: match.opponent,
            matchDate: match.matchDate,
            format: match.format,
            overs: match.overs,
            batted: bat != null,
            runsScored: bat?.runs ?? 0,
            ballsFaced: bat?.balls ?? 0,
            fours: bat?.fours ?? 0,
            sixes: bat?.sixes ?? 0,
            isOut: bat?.isOut ?? false,
            bowled: bowl != null,
            legalBallsBowled: bowl?.legalBalls ?? 0,
            maidens: bowl?.maidens ?? 0,
            runsConceded: bowl?.runsConceded ?? 0,
            wicketsTaken: bowl?.wickets ?? 0,
            catches: catches,
            runOuts: runOuts,
            stumpings: stumpings,
            isPotm: isPotm,
          ),
        );
      }
    }

    return squad.map((player) {
      final history = perfsByPlayer[player.id] ?? const [];
      return _aggregate(player, history);
    }).toList();
  }

  static PlayerCareerStats _aggregate(
    PlayerProfile player,
    List<PlayerMatchPerformance> history,
  ) {
    int inningsBatted = 0;
    int notOuts = 0;
    int totalRuns = 0;
    int ballsFaced = 0;
    int highestScore = 0;
    bool highestScoreNotOut = false;
    int fours = 0;
    int sixes = 0;
    int thirties = 0;
    int fifties = 0;
    int hundreds = 0;

    int matchesBowled = 0;
    int legalBallsBowled = 0;
    int maidens = 0;
    int runsConceded = 0;
    int totalWickets = 0;
    int bestWickets = 0;
    int bestRuns = 0;
    int threeWickets = 0;
    int fiveWickets = 0;

    int catches = 0;
    int runOuts = 0;
    int stumpings = 0;
    int potmAwards = 0;

    for (final perf in history) {
      if (perf.batted) {
        inningsBatted += 1;
        if (!perf.isOut) notOuts += 1;
        totalRuns += perf.runsScored;
        ballsFaced += perf.ballsFaced;
        fours += perf.fours;
        sixes += perf.sixes;

        if (perf.runsScored >= 100) {
          hundreds += 1;
        } else if (perf.runsScored >= 50) {
          fifties += 1;
        } else if (perf.runsScored >= 30) {
          thirties += 1;
        }

        if (perf.runsScored > highestScore ||
            (perf.runsScored == highestScore && !perf.isOut)) {
          highestScore = perf.runsScored;
          highestScoreNotOut = !perf.isOut;
        }
      }

      if (perf.bowled) {
        matchesBowled += 1;
        legalBallsBowled += perf.legalBallsBowled;
        maidens += perf.maidens;
        runsConceded += perf.runsConceded;
        totalWickets += perf.wicketsTaken;

        if (perf.wicketsTaken >= 5) {
          fiveWickets += 1;
        } else if (perf.wicketsTaken >= 3) {
          threeWickets += 1;
        }

        if (perf.wicketsTaken > bestWickets ||
            (perf.wicketsTaken == bestWickets &&
                (matchesBowled == 1 || perf.runsConceded < bestRuns))) {
          bestWickets = perf.wicketsTaken;
          bestRuns = perf.runsConceded;
        }
      }

      catches += perf.catches;
      runOuts += perf.runOuts;
      stumpings += perf.stumpings;
      if (perf.isPotm) potmAwards += 1;
    }

    return PlayerCareerStats(
      player: player,
      matchesPlayed: history.length,
      inningsBatted: inningsBatted,
      notOuts: notOuts,
      totalRuns: totalRuns,
      ballsFaced: ballsFaced,
      highestScore: highestScore,
      highestScoreNotOut: highestScoreNotOut,
      fours: fours,
      sixes: sixes,
      thirties: thirties,
      fifties: fifties,
      hundreds: hundreds,
      matchesBowled: matchesBowled,
      legalBallsBowled: legalBallsBowled,
      maidens: maidens,
      runsConceded: runsConceded,
      totalWickets: totalWickets,
      bestBowlingWickets: bestWickets,
      bestBowlingRuns: bestRuns,
      threeWicketHauls: threeWickets,
      fiveWicketHauls: fiveWickets,
      catches: catches,
      runOuts: runOuts,
      stumpings: stumpings,
      potmAwards: potmAwards,
      matchHistory: history,
    );
  }
}
