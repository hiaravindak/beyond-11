import 'package:beyond_11/core/theme/app_theme.dart';
import 'package:beyond_11/features/matches/domain/cricket_match.dart';
import 'package:beyond_11/features/scoring/data/scoring_repository.dart';
import 'package:beyond_11/features/scoring/domain/delivery_event.dart';
import 'package:beyond_11/features/scoring/presentation/providers/scoring_providers.dart';
import 'package:beyond_11/features/scoring/presentation/screens/match_scorecard_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class MockScoringRepo extends Mock implements ScoringRepository {}

void main() {
  testWidgets('MatchScorecardScreen displays batting, bowling, and extras',
      (tester) async {
    final mockRepo = MockScoringRepo();
    final match = CricketMatch(
      id: 'm1',
      title: 'Sunday Cup',
      opponent: 'Titans XI',
      venue: 'Central Ground',
      matchDate: DateTime(2026, 12, 29),
      format: MatchFormat.overs20,
      overs: 20,
      status: MatchStatus.completed,
      resultSummary: 'BEYOND 11 won by 25 runs',
    );

    final events = [
      DeliveryEvent(
        id: DeliveryEvent.buildId('m1', 1, 1),
        matchId: 'm1',
        inningsNumber: 1,
        sequenceNumber: 1,
        strikerId: 'ak',
        strikerName: 'AK',
        nonStrikerId: 'p2',
        nonStrikerName: 'Rohit',
        bowlerId: 'b1',
        bowlerName: 'Starc',
        runsOffBat: 6,
        createdAt: DateTime(2026, 12, 29),
      ),
    ];

    when(() => mockRepo.watchInningsConfigs('m1'))
        .thenAnswer((_) => Stream.value(const []));
    when(() => mockRepo.watchDeliveries('m1'))
        .thenAnswer((_) => Stream.value(events));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          scoringRepositoryProvider.overrideWithValue(mockRepo),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: MatchScorecardScreen(match: match),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('BEYOND 11 • 6/0'), findsOneWidget);
    expect(find.text('AK'), findsOneWidget);
    expect(find.text('Starc'), findsOneWidget);
    expect(find.text('BEYOND 11 won by 25 runs'), findsOneWidget);
  });
}
