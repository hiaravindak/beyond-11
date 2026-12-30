import '../../matches/domain/cricket_match.dart';
import '../../players/domain/player_profile.dart';
import '../../scoring/domain/delivery_event.dart';
import '../../statistics/domain/player_career_stats.dart';
import '../../statistics/domain/statistics_engine.dart';

enum PerformanceCardType {
  playerOfTheMatch('PLAYER OF THE MATCH'),
  bestBatter('BEST BATTER'),
  bestBowler('BEST BOWLER'),
  mostEconomical('MOST ECONOMICAL BOWLER'),
  bestAllRounder('BEST ALL-ROUNDER'),
  individual('MATCH PERFORMANCE');

  const PerformanceCardType(this.awardTitle);
  final String awardTitle;
}

class PerformanceCardData {
  const PerformanceCardData({
    required this.cardId,
    required this.type,
    required this.player,
    required this.match,
    required this.performance,
  });

  final String cardId;
  final PerformanceCardType type;
  final PlayerProfile player;
  final CricketMatch match;
  final PlayerMatchPerformance performance;
}

/// Generates award and individual performance cards strictly from published
/// match records, preventing duplicates via deterministic [cardId]s.
abstract final class PerformanceCardGenerator {
  static List<PerformanceCardData> generateForMatch({
    required CricketMatch match,
    required List<PlayerProfile> squad,
    required List<DeliveryEvent> deliveries,
  }) {
    if (match.status != MatchStatus.completed) return const [];

    final stats = StatisticsEngine.computeCareerStatsForSquad(
      squad: squad,
      matches: [match],
      deliveriesByMatch: {match.id: deliveries},
    );

    final participants = stats
        .where((s) => s.matchHistory.isNotEmpty)
        .map((s) => (player: s.player, perf: s.matchHistory.first))
        .toList();

    if (participants.isEmpty) return const [];

    final cards = <String, PerformanceCardData>{};

    void addCard(
      PerformanceCardType type,
      PlayerProfile player,
      PlayerMatchPerformance perf,
    ) {
      final id = '${match.id}_${type.name}_${player.id}';
      cards.putIfAbsent(
        id,
        () => PerformanceCardData(
          cardId: id,
          type: type,
          player: player,
          match: match,
          performance: perf,
        ),
      );
    }

    // 1. Player of the Match
    if (match.playerOfTheMatchId != null &&
        match.playerOfTheMatchId!.isNotEmpty) {
      final potm = participants
          .where((p) => p.player.id == match.playerOfTheMatchId)
          .firstOrNull;
      if (potm != null) {
        addCard(PerformanceCardType.playerOfTheMatch, potm.player, potm.perf);
      }
    }

    // 2. Best Batter
    final batters = participants.where((p) => p.perf.batted).toList()
      ..sort((a, b) {
        final cmp = b.perf.runsScored.compareTo(a.perf.runsScored);
        if (cmp != 0) return cmp;
        return b.perf.battingStrikeRate.compareTo(a.perf.battingStrikeRate);
      });
    if (batters.isNotEmpty && batters.first.perf.runsScored > 0) {
      addCard(
        PerformanceCardType.bestBatter,
        batters.first.player,
        batters.first.perf,
      );
    }

    // 3. Best Bowler
    final bowlers = participants.where((p) => p.perf.bowled).toList()
      ..sort((a, b) {
        final cmp = b.perf.wicketsTaken.compareTo(a.perf.wicketsTaken);
        if (cmp != 0) return cmp;
        return a.perf.runsConceded.compareTo(b.perf.runsConceded);
      });
    if (bowlers.isNotEmpty && bowlers.first.perf.wicketsTaken > 0) {
      addCard(
        PerformanceCardType.bestBowler,
        bowlers.first.player,
        bowlers.first.perf,
      );
    }

    // 4. Most Economical Bowler (min 2 overs = 12 legal balls)
    final econBowlers = participants
        .where((p) => p.perf.legalBallsBowled >= 12)
        .toList()
      ..sort(
        (a, b) => a.perf.bowlingEconomy.compareTo(b.perf.bowlingEconomy),
      );
    if (econBowlers.isNotEmpty) {
      addCard(
        PerformanceCardType.mostEconomical,
        econBowlers.first.player,
        econBowlers.first.perf,
      );
    }

    // 5. Best All-Rounder
    final allRounders = List.of(participants)
      ..sort(
        (a, b) => b.perf.allRoundPoints.compareTo(a.perf.allRoundPoints),
      );
    if (allRounders.isNotEmpty && allRounders.first.perf.allRoundPoints > 0) {
      addCard(
        PerformanceCardType.bestAllRounder,
        allRounders.first.player,
        allRounders.first.perf,
      );
    }

    // 6. Individual Player Match Performance cards
    for (final p in participants) {
      addCard(PerformanceCardType.individual, p.player, p.perf);
    }

    return cards.values.toList();
  }
}
