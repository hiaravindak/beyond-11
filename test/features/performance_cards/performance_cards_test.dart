import 'package:beyond_11/core/theme/app_theme.dart';
import 'package:beyond_11/features/matches/domain/cricket_match.dart';
import 'package:beyond_11/features/performance_cards/domain/performance_card_data.dart';
import 'package:beyond_11/features/performance_cards/presentation/widgets/performance_card_canvas.dart';
import 'package:beyond_11/features/players/domain/player_profile.dart';
import 'package:beyond_11/features/scoring/domain/delivery_event.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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

  final completedMatch = CricketMatch(
    id: 'm1',
    title: 'Finals',
    opponent: 'Titans XI',
    venue: 'Central Ground',
    matchDate: DateTime(2026, 12, 29),
    format: MatchFormat.overs20,
    overs: 20,
    status: MatchStatus.completed,
    playerOfTheMatchId: 'ak',
  );

  test('PerformanceCardGenerator generates award and individual cards without duplicates', () {
    final deliveries = [
      for (int i = 1; i <= 12; i++)
        DeliveryEvent(
          id: DeliveryEvent.buildId('m1', 1, i),
          matchId: 'm1',
          inningsNumber: 1,
          sequenceNumber: i,
          strikerId: 'ak',
          strikerName: 'AK',
          nonStrikerId: 'p2',
          nonStrikerName: 'Rohit',
          bowlerId: 'opp_b',
          bowlerName: 'Opp',
          runsOffBat: 4,
          createdAt: DateTime(2026, 12, 29),
        ),
      for (int i = 13; i <= 24; i++)
        DeliveryEvent(
          id: DeliveryEvent.buildId('m1', 2, i),
          matchId: 'm1',
          inningsNumber: 2,
          sequenceNumber: i,
          strikerId: 'opp_1',
          strikerName: 'Opp1',
          nonStrikerId: 'opp_2',
          nonStrikerName: 'Opp2',
          bowlerId: 'ak',
          bowlerName: 'AK',
          runsOffBat: 1,
          isWicket: i == 24,
          dismissalType: i == 24 ? DismissalType.bowled : null,
          dismissedBatterId: i == 24 ? 'opp_1' : null,
          createdAt: DateTime(2026, 12, 29),
        ),
    ];

    final cards = PerformanceCardGenerator.generateForMatch(
      match: completedMatch,
      squad: const [ak],
      deliveries: deliveries,
    );

    final ids = cards.map((c) => c.cardId).toSet();
    expect(ids.length, cards.length);
    expect(
      cards.any((c) => c.type == PerformanceCardType.playerOfTheMatch),
      isTrue,
    );
    expect(
      cards.any((c) => c.type == PerformanceCardType.bestBatter),
      isTrue,
    );
    expect(
      cards.any((c) => c.type == PerformanceCardType.mostEconomical),
      isTrue,
    );
    expect(
      cards.any((c) => c.type == PerformanceCardType.individual),
      isTrue,
    );
  });

  testWidgets('PerformanceCardCanvas renders 1080x1350 card with AK #33 founder badge',
      (tester) async {
    final cards = PerformanceCardGenerator.generateForMatch(
      match: completedMatch,
      squad: const [ak],
      deliveries: [
        DeliveryEvent(
          id: DeliveryEvent.buildId('m1', 1, 1),
          matchId: 'm1',
          inningsNumber: 1,
          sequenceNumber: 1,
          strikerId: 'ak',
          strikerName: 'AK',
          nonStrikerId: 'p2',
          nonStrikerName: 'Rohit',
          bowlerId: 'opp_b',
          bowlerName: 'Opp',
          runsOffBat: 6,
          createdAt: DateTime(2026, 12, 29),
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: FittedBox(
            child: PerformanceCardCanvas(data: cards.first),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('BEYOND 11'), findsOneWidget);
    expect(find.text('FOUNDER • #33'), findsOneWidget);
    expect(find.text('PLAYER OF THE MATCH'), findsOneWidget);
    expect(find.text('AK – #33'), findsOneWidget);
  });
}
