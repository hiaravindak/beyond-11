import 'package:beyond_11/features/scoring/domain/delivery_event.dart';
import 'package:beyond_11/features/scoring/domain/scoring_engine.dart';
import 'package:flutter_test/flutter_test.dart';

DeliveryEvent _ball({
  required int seq,
  String strikerId = 'p1',
  String strikerName = 'AK',
  String nonStrikerId = 'p2',
  String nonStrikerName = 'Rohit',
  String bowlerId = 'b1',
  String bowlerName = 'Starc',
  int runsOffBat = 0,
  ExtraType extraType = ExtraType.none,
  int extraRuns = 0,
  bool isWicket = false,
  DismissalType? dismissalType,
  String? dismissedBatterId,
  String? fielderName,
}) {
  return DeliveryEvent(
    id: DeliveryEvent.buildId('m1', 1, seq),
    matchId: 'm1',
    inningsNumber: 1,
    sequenceNumber: seq,
    strikerId: strikerId,
    strikerName: strikerName,
    nonStrikerId: nonStrikerId,
    nonStrikerName: nonStrikerName,
    bowlerId: bowlerId,
    bowlerName: bowlerName,
    runsOffBat: runsOffBat,
    extraType: extraType,
    extraRuns: extraRuns,
    isWicket: isWicket,
    dismissalType: dismissalType,
    dismissedBatterId: dismissedBatterId,
    fielderName: fielderName,
    createdAt: DateTime(2026, 12, 29),
  );
}

void main() {
  group('ScoringEngine', () {
    test('calculates runs, boundaries, strike rotation, and over completion', () {
      final events = [
        _ball(seq: 1, runsOffBat: 4), // AK 4*
        _ball(seq: 2, runsOffBat: 1), // AK 5, rotates to Rohit
        _ball(
          seq: 3,
          strikerId: 'p2',
          strikerName: 'Rohit',
          nonStrikerId: 'p1',
          nonStrikerName: 'AK',
          runsOffBat: 6,
        ), // Rohit 6*
        _ball(
          seq: 4,
          strikerId: 'p2',
          strikerName: 'Rohit',
          nonStrikerId: 'p1',
          nonStrikerName: 'AK',
          runsOffBat: 0,
        ),
        _ball(
          seq: 5,
          strikerId: 'p2',
          strikerName: 'Rohit',
          nonStrikerId: 'p1',
          nonStrikerName: 'AK',
          runsOffBat: 2,
        ),
        _ball(
          seq: 6,
          strikerId: 'p2',
          strikerName: 'Rohit',
          nonStrikerId: 'p1',
          nonStrikerName: 'AK',
          runsOffBat: 0,
        ), // End of over -> rotates back to AK
      ];

      final state = ScoringEngine.computeInnings(
        inningsNumber: 1,
        battingTeamName: 'BEYOND 11',
        bowlingTeamName: 'Titans',
        maxOvers: 20,
        events: events,
      );

      expect(state.totalRuns, 13);
      expect(state.legalBalls, 6);
      expect(state.oversString, '1.0');
      expect(state.currentRunRate, closeTo(13.0, 0.01));
      expect(state.isOverJustCompleted, isTrue);
      expect(state.nextStrikerId, 'p1');
      expect(state.nextNonStrikerId, 'p2');

      final ak = state.batters.firstWhere((b) => b.playerId == 'p1');
      expect(ak.runs, 5);
      expect(ak.fours, 1);
      final rohit = state.batters.firstWhere((b) => b.playerId == 'p2');
      expect(rohit.runs, 8);
      expect(rohit.sixes, 1);
    });

    test('handles wides, no-balls, byes, leg-byes, and maiden overs', () {
      final events = [
        _ball(seq: 1, extraType: ExtraType.wide, extraRuns: 1), // illegal, bowler +1
        _ball(seq: 2, extraType: ExtraType.noBall, extraRuns: 1, runsOffBat: 4), // illegal, bowler +5
        _ball(seq: 3, extraType: ExtraType.bye, extraRuns: 2), // legal, bowler +0
        _ball(seq: 4, extraType: ExtraType.legBye, extraRuns: 1), // legal, bowler +0
        _ball(seq: 5, runsOffBat: 0),
        _ball(seq: 6, runsOffBat: 0),
        _ball(seq: 7, runsOffBat: 0),
        _ball(seq: 8, runsOffBat: 0), // 6th legal ball
      ];

      final state = ScoringEngine.computeInnings(
        inningsNumber: 1,
        battingTeamName: 'BEYOND 11',
        bowlingTeamName: 'Titans',
        maxOvers: 20,
        events: events,
      );

      expect(state.totalRuns, 9); // 1 + 5 + 2 + 1
      expect(state.legalBalls, 6);
      expect(state.oversString, '1.0');
      expect(state.extras.wides, 1);
      expect(state.extras.noBalls, 1);
      expect(state.extras.byes, 2);
      expect(state.extras.legByes, 1);
      expect(state.extras.total, 5);

      final bowler = state.bowlers.first;
      expect(bowler.runsConceded, 6); // 1wd + 1nb + 4bat (byes/lb excluded)
      expect(bowler.maidens, 0);
    });

    test('awards maiden over when only byes are conceded', () {
      final events = [
        for (int i = 1; i <= 5; i++) _ball(seq: i, runsOffBat: 0),
        _ball(seq: 6, extraType: ExtraType.bye, extraRuns: 4),
      ];

      final state = ScoringEngine.computeInnings(
        inningsNumber: 1,
        battingTeamName: 'BEYOND 11',
        bowlingTeamName: 'Titans',
        maxOvers: 20,
        events: events,
      );

      expect(state.totalRuns, 4);
      expect(state.bowlers.first.runsConceded, 0);
      expect(state.bowlers.first.maidens, 1);
    });

    test('records wickets, fall of wickets, and run out without bowler credit', () {
      final events = [
        _ball(seq: 1, runsOffBat: 4),
        _ball(
          seq: 2,
          isWicket: true,
          dismissalType: DismissalType.caught,
          dismissedBatterId: 'p1',
          fielderName: 'Smith',
        ),
        _ball(
          seq: 3,
          strikerId: 'p3',
          strikerName: 'Gill',
          isWicket: true,
          dismissalType: DismissalType.runOut,
          dismissedBatterId: 'p3',
          fielderName: 'Jadeja',
        ),
      ];

      final state = ScoringEngine.computeInnings(
        inningsNumber: 1,
        battingTeamName: 'BEYOND 11',
        bowlingTeamName: 'Titans',
        maxOvers: 20,
        events: events,
      );

      expect(state.wickets, 2);
      expect(state.fallOfWickets.length, 2);
      expect(state.fallOfWickets[0].score, 4);
      expect(state.fallOfWickets[0].dismissalText, 'c Smith b Starc');
      expect(state.fallOfWickets[1].dismissalText, 'run out (Jadeja)');
      expect(state.bowlers.first.wickets, 1); // Only caught credited to bowler
    });

    test('calculates 2nd innings target, RRR, and match result', () {
      final inn1 = ScoringEngine.computeInnings(
        inningsNumber: 1,
        battingTeamName: 'BEYOND 11',
        bowlingTeamName: 'Titans',
        maxOvers: 10,
        events: [_ball(seq: 1, runsOffBat: 6)],
      );

      final inn2 = ScoringEngine.computeInnings(
        inningsNumber: 2,
        battingTeamName: 'Titans',
        bowlingTeamName: 'BEYOND 11',
        maxOvers: 10,
        target: inn1.totalRuns + 1, // 7
        events: [_ball(seq: 1, runsOffBat: 4)],
      );

      expect(inn2.target, 7);
      expect(inn2.runsRequired, 3);
      expect(inn2.ballsRemaining, 59);
      expect(inn2.requiredRunRate, closeTo(3 * 6 / 59, 0.01));

      final result = ScoringEngine.computeMatchResult(
        firstInnings: inn1,
        secondInnings: inn2,
      );
      expect(result.winner, 'BEYOND 11');
      expect(result.summary, 'BEYOND 11 won by 2 runs');
    });
  });
}
