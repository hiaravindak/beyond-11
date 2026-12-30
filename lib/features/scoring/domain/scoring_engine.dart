import 'delivery_event.dart';
import 'innings_state.dart';

class _MutableBatter {
  _MutableBatter(this.id, this.name);

  final String id;
  final String name;
  int runs = 0;
  int balls = 0;
  int fours = 0;
  int sixes = 0;
  bool isOut = false;
  String dismissalText = 'not out';

  BatterInningsStats toImmutable() => BatterInningsStats(
        playerId: id,
        playerName: name,
        runs: runs,
        balls: balls,
        fours: fours,
        sixes: sixes,
        isOut: isOut,
        dismissalText: dismissalText,
      );
}

class _MutableBowler {
  _MutableBowler(this.id, this.name);

  final String id;
  final String name;
  int legalBalls = 0;
  int maidens = 0;
  int runsConceded = 0;
  int wickets = 0;

  BowlerInningsStats toImmutable() => BowlerInningsStats(
        playerId: id,
        playerName: name,
        legalBalls: legalBalls,
        maidens: maidens,
        runsConceded: runsConceded,
        wickets: wickets,
      );
}

/// Deterministic, event-sourced cricket scoring engine.
///
/// Recomputing from the ordered list of [DeliveryEvent]s guarantees that
/// undo, delivery corrections, and offline sync produce 100% consistent totals.
abstract final class ScoringEngine {
  static InningsComputedState computeInnings({
    required int inningsNumber,
    required String battingTeamName,
    required String bowlingTeamName,
    required int maxOvers,
    required List<DeliveryEvent> events,
    int? target,
    bool isDeclared = false,
  }) {
    final sorted = List<DeliveryEvent>.from(events)
      ..sort((a, b) => a.sequenceNumber.compareTo(b.sequenceNumber));

    final batters = <String, _MutableBatter>{};
    final bowlers = <String, _MutableBowler>{};
    final fallOfWickets = <FallOfWicket>[];

    int totalRuns = 0;
    int wickets = 0;
    int legalBalls = 0;

    int wides = 0;
    int noBalls = 0;
    int byes = 0;
    int legByes = 0;

    int overLegalCount = 0;
    int overBowlerRuns = 0;
    var currentOverBadges = <String>[];

    String? nextStrikerId;
    String? nextNonStrikerId;
    String? lastBowlerId;

    for (final e in sorted) {
      if (overLegalCount == 0 && currentOverBadges.isNotEmpty) {
        // Previous over finished; start fresh badge list on the first ball of new over.
        currentOverBadges = <String>[];
      }

      final striker = batters.putIfAbsent(
        e.strikerId,
        () => _MutableBatter(e.strikerId, e.strikerName),
      );
      batters.putIfAbsent(
        e.nonStrikerId,
        () => _MutableBatter(e.nonStrikerId, e.nonStrikerName),
      );
      final bowler = bowlers.putIfAbsent(
        e.bowlerId,
        () => _MutableBowler(e.bowlerId, e.bowlerName),
      );

      totalRuns += e.totalRunsOnBall;

      switch (e.extraType) {
        case ExtraType.wide:
          wides += e.extraRuns;
        case ExtraType.noBall:
          noBalls += 1;
          if (e.extraRuns > 1) {
            byes += (e.extraRuns - 1);
          }
          striker.balls += 1;
          striker.runs += e.runsOffBat;
          if (e.runsOffBat == 4) striker.fours += 1;
          if (e.runsOffBat == 6) striker.sixes += 1;
        case ExtraType.bye:
          byes += e.extraRuns;
          striker.balls += 1;
        case ExtraType.legBye:
          legByes += e.extraRuns;
          striker.balls += 1;
        case ExtraType.none:
          striker.balls += 1;
          striker.runs += e.runsOffBat;
          if (e.runsOffBat == 4) striker.fours += 1;
          if (e.runsOffBat == 6) striker.sixes += 1;
      }

      bowler.runsConceded += e.runsChargedToBowler;
      overBowlerRuns += e.runsChargedToBowler;
      currentOverBadges.add(e.shortBadge);

      if (e.isLegalDelivery) {
        legalBalls += 1;
        bowler.legalBalls += 1;
        overLegalCount += 1;
      }

      nextStrikerId = e.strikerId;
      nextNonStrikerId = e.nonStrikerId;
      lastBowlerId = e.bowlerId;

      if (e.isWicket) {
        final dType = e.dismissalType ?? DismissalType.bowled;
        final dismissedId = e.dismissedBatterId ?? e.strikerId;
        final dismissed = batters[dismissedId] ?? striker;
        final dismissalText = formatDismissal(
          type: dType,
          bowlerName: e.bowlerName,
          fielderName: e.fielderName,
        );

        dismissed.isOut = dType != DismissalType.retiredHurt;
        dismissed.dismissalText = dismissalText;

        if (dType != DismissalType.retiredHurt) {
          wickets += 1;
          if (dType.creditsBowler) {
            bowler.wickets += 1;
          }
          fallOfWickets.add(
            FallOfWicket(
              wicketNumber: wickets,
              score: totalRuns,
              overString: '${legalBalls ~/ 6}.${legalBalls % 6}',
              batterName: dismissed.name,
              dismissalText: dismissalText,
            ),
          );
        }

        // Rotate strike if runs were completed before wicket, then clear dismissed slot.
        if (e.strikeRotationRuns.isOdd) {
          final temp = nextStrikerId;
          nextStrikerId = nextNonStrikerId;
          nextNonStrikerId = temp;
        }
        if (nextStrikerId == dismissedId) {
          nextStrikerId = null;
        } else if (nextNonStrikerId == dismissedId) {
          nextNonStrikerId = null;
        }
      } else if (e.strikeRotationRuns.isOdd) {
        final temp = nextStrikerId;
        nextStrikerId = nextNonStrikerId;
        nextNonStrikerId = temp;
      }

      if (overLegalCount == 6) {
        if (overBowlerRuns == 0) {
          bowler.maidens += 1;
        }
        overLegalCount = 0;
        overBowlerRuns = 0;

        // End of over: swap striker and non-striker.
        final temp = nextStrikerId;
        nextStrikerId = nextNonStrikerId;
        nextNonStrikerId = temp;
      }
    }

    return InningsComputedState(
      inningsNumber: inningsNumber,
      battingTeamName: battingTeamName,
      bowlingTeamName: bowlingTeamName,
      maxOvers: maxOvers,
      totalRuns: totalRuns,
      wickets: wickets,
      legalBalls: legalBalls,
      extras: ExtrasBreakdown(
        wides: wides,
        noBalls: noBalls,
        byes: byes,
        legByes: legByes,
      ),
      batters: batters.values.map((b) => b.toImmutable()).toList(),
      bowlers: bowlers.values.map((b) => b.toImmutable()).toList(),
      fallOfWickets: fallOfWickets,
      currentOverBadges: currentOverBadges,
      target: target,
      nextStrikerId: nextStrikerId,
      nextNonStrikerId: nextNonStrikerId,
      lastBowlerId: lastBowlerId,
      isDeclared: isDeclared,
    );
  }

  static String formatDismissal({
    required DismissalType type,
    required String bowlerName,
    String? fielderName,
  }) {
    final fielder = fielderName?.trim();
    return switch (type) {
      DismissalType.bowled => 'b $bowlerName',
      DismissalType.caught => fielder != null && fielder.isNotEmpty
          ? 'c $fielder b $bowlerName'
          : 'c & b $bowlerName',
      DismissalType.lbw => 'lbw b $bowlerName',
      DismissalType.stumped => fielder != null && fielder.isNotEmpty
          ? 'st $fielder b $bowlerName'
          : 'st b $bowlerName',
      DismissalType.hitWicket => 'hit wicket b $bowlerName',
      DismissalType.runOut => fielder != null && fielder.isNotEmpty
          ? 'run out ($fielder)'
          : 'run out',
      DismissalType.retiredOut => 'retired out',
      DismissalType.retiredHurt => 'retired hurt',
      DismissalType.other => 'out',
    };
  }

  /// Generates the official match result string from two completed innings.
  static ({String winner, String margin, String summary}) computeMatchResult({
    required InningsComputedState firstInnings,
    required InningsComputedState secondInnings,
  }) {
    if (secondInnings.totalRuns > firstInnings.totalRuns) {
      final wicketsRemaining = (10 - secondInnings.wickets).clamp(1, 10);
      final margin = '$wicketsRemaining wicket${wicketsRemaining == 1 ? '' : 's'}';
      return (
        winner: secondInnings.battingTeamName,
        margin: margin,
        summary: '${secondInnings.battingTeamName} won by $margin',
      );
    } else if (firstInnings.totalRuns > secondInnings.totalRuns) {
      final runDiff = firstInnings.totalRuns - secondInnings.totalRuns;
      final margin = '$runDiff run${runDiff == 1 ? '' : 's'}';
      return (
        winner: firstInnings.battingTeamName,
        margin: margin,
        summary: '${firstInnings.battingTeamName} won by $margin',
      );
    } else {
      return (
        winner: 'Tied',
        margin: 'Match Tied',
        summary: 'Match Tied (${firstInnings.totalRuns} each)',
      );
    }
  }
}
