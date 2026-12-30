import 'dart:async';

import 'package:beyond_11/features/scoring/domain/delivery_event.dart';
import 'package:beyond_11/features/scoring/presentation/providers/scoring_providers.dart';
import 'package:beyond_11/features/scoring/presentation/widgets/scoring_celebration_overlay.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

DeliveryEvent _ev({
  required int seq,
  int runs = 0,
  ExtraType extra = ExtraType.none,
  bool isWicket = false,
  DismissalType? dismissal,
  String bowlerId = 'b1',
  String bowlerName = 'Hari',
}) {
  return DeliveryEvent(
    id: 'm1_inn1_seq$seq',
    matchId: 'm1',
    inningsNumber: 1,
    sequenceNumber: seq,
    strikerId: 'bat1',
    strikerName: 'Rethick',
    nonStrikerId: 'bat2',
    nonStrikerName: 'Kanth',
    bowlerId: bowlerId,
    bowlerName: bowlerName,
    runsOffBat: runs,
    extraType: extra,
    isWicket: isWicket,
    dismissalType: dismissal,
    dismissedBatterName: isWicket ? 'Rethick' : null,
    createdAt: DateTime(2026, 12, 30, 10, 0, seq),
  );
}

void main() {
  group('detectCelebrationEvent', () {
    test('detects Four, Six, Wicket, and Hat-Trick accurately', () {
      final four = _ev(seq: 1, runs: 4);
      expect(detectCelebrationEvent([four], four)?.kind, ScoringCelebrationKind.four);

      final six = _ev(seq: 2, runs: 6);
      expect(detectCelebrationEvent([four, six], six)?.kind, ScoringCelebrationKind.six);

      final w1 = _ev(seq: 3, isWicket: true, dismissal: DismissalType.bowled);
      expect(detectCelebrationEvent([four, six, w1], w1)?.kind, ScoringCelebrationKind.wicket);

      final w2 = _ev(seq: 4, isWicket: true, dismissal: DismissalType.caught);
      expect(detectCelebrationEvent([four, six, w1, w2], w2)?.kind, ScoringCelebrationKind.wicket);

      final w3 = _ev(seq: 5, isWicket: true, dismissal: DismissalType.lbw);
      final hatTrick = detectCelebrationEvent([four, six, w1, w2, w3], w3);
      expect(hatTrick?.kind, ScoringCelebrationKind.hatTrick);
      expect(hatTrick?.playerLabel, 'Hari');
    });

    test('does not trigger hat-trick when separated by dot ball or run-out', () {
      final w1 = _ev(seq: 1, isWicket: true, dismissal: DismissalType.bowled);
      final w2 = _ev(seq: 2, isWicket: true, dismissal: DismissalType.runOut);
      final w3 = _ev(seq: 3, isWicket: true, dismissal: DismissalType.caught);

      expect(
        detectCelebrationEvent([w1, w2, w3], w3)?.kind,
        ScoringCelebrationKind.wicket,
      );
    });
  });

  group('LiveScoringCelebrationLayer', () {
    testWidgets('ignores initial historical events and shows 3s overlay only for new boundary',
        (tester) async {
      final ctrl = StreamController<List<DeliveryEvent>>.broadcast();
      addTearDown(ctrl.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            remoteDeliveriesProvider('m1').overrideWith((_) => ctrl.stream),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: LiveScoringCelebrationLayer(
                matchId: 'm1',
                enabled: true,
                child: SizedBox.expand(),
              ),
            ),
          ),
        ),
      );

      // Historical load with a 6 must NOT celebrate.
      ctrl.add([_ev(seq: 1, runs: 6)]);
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('SIX!'), findsNothing);

      // New live 4 arrives -> shows FOUR! overlay, then clears after 3 seconds.
      ctrl.add([_ev(seq: 1, runs: 6), _ev(seq: 2, runs: 4)]);
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('FOUR!'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 3100));
      expect(find.text('FOUR!'), findsNothing);
    });
  });
}
