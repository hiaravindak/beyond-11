import 'dart:typed_data';

import 'package:beyond_11/core/mock/mock_club_store.dart';
import 'package:beyond_11/core/mock/mock_repositories.dart';
import 'package:beyond_11/core/theme/app_theme.dart';
import 'package:beyond_11/features/auth/presentation/providers/auth_providers.dart';
import 'package:beyond_11/features/matches/domain/cricket_match.dart';
import 'package:beyond_11/features/scoring/data/scorecard_pdf_service.dart';
import 'package:beyond_11/features/scoring/domain/delivery_event.dart';
import 'package:beyond_11/features/scoring/domain/scoring_engine.dart';
import 'package:beyond_11/features/scoring/presentation/screens/live_scoring_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('ScorecardPdfService', () {
    test('builds meaningful filename from opponent and match date', () {
      final match = CricketMatch(
        id: 'm1',
        title: 'Sunday Clash',
        opponent: 'Metro Kings CC',
        venue: 'YMCA Ground',
        matchDate: DateTime(2026, 12, 30, 9, 30),
        format: MatchFormat.overs20,
        overs: 20,
        status: MatchStatus.completed,
      );

      expect(
        ScorecardPdfService.buildFilename(match),
        'BEYOND_11_vs_Metro_Kings_CC_2026-12-30.pdf',
      );
    });

    test('generates valid multi-innings PDF bytes with partnerships and long names',
        () async {
      final now = DateTime(2026, 12, 30);
      final match = CricketMatch(
        id: 'm_pdf',
        title: 'Championship Final',
        opponent: 'Royal Challengers XI',
        venue: 'SPIC Cricket Ground',
        matchDate: now,
        format: MatchFormat.overs20,
        overs: 20,
        status: MatchStatus.completed,
        tossWinner: 'BEYOND 11',
        tossDecision: 'Bat First',
        resultSummary: 'BEYOND 11 won by 18 runs',
        playerOfTheMatchName: 'Aravindkumar Sakthivel',
      );

      final inn1Events = [
        DeliveryEvent(
          id: 'e1',
          matchId: 'm_pdf',
          inningsNumber: 1,
          sequenceNumber: 1,
          strikerId: 'p1',
          strikerName: 'Aravindkumar Sakthivel (Captain)',
          nonStrikerId: 'p2',
          nonStrikerName: 'HARI (#01)',
          bowlerId: 'b1',
          bowlerName: 'S. Venkataramanan',
          runsOffBat: 4,
          createdAt: now,
        ),
        DeliveryEvent(
          id: 'e2',
          matchId: 'm_pdf',
          inningsNumber: 1,
          sequenceNumber: 2,
          strikerId: 'p1',
          strikerName: 'Aravindkumar Sakthivel (Captain)',
          nonStrikerId: 'p2',
          nonStrikerName: 'HARI (#01)',
          bowlerId: 'b1',
          bowlerName: 'S. Venkataramanan',
          runsOffBat: 0,
          isWicket: true,
          dismissalType: DismissalType.caught,
          dismissedBatterId: 'p1',
          dismissedBatterName: 'Aravindkumar Sakthivel (Captain)',
          fielderName: 'R. Karthik',
          createdAt: now,
        ),
      ];

      final inn1 = ScoringEngine.computeInnings(
        inningsNumber: 1,
        battingTeamName: 'BEYOND 11',
        bowlingTeamName: match.opponent,
        maxOvers: 20,
        events: inn1Events,
      );

      final inn2 = ScoringEngine.computeInnings(
        inningsNumber: 2,
        battingTeamName: match.opponent,
        bowlingTeamName: 'BEYOND 11',
        maxOvers: 20,
        events: const [],
        target: 5,
      );

      final Uint8List bytes = await ScorecardPdfService.buildPdfBytes(
        match: match,
        firstInnings: inn1,
        firstInningsEvents: inn1Events,
        secondInnings: inn2,
        secondInningsEvents: const [],
      );

      expect(bytes.length, greaterThan(500));
      // PDF magic header "%PDF-"
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');

      final partnerships = ScorecardPdfService.computePartnerships(inn1Events);
      expect(partnerships.length, 1);
      expect(partnerships.first.runs, 4);
      expect(partnerships.first.balls, 2);
    });
  });

  group('LiveScoringScreen', () {
    testWidgets(
        'renders on 360x800, records runs/extras/undo, and opens player sheet without layout errors',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final store = MockClubStore(seedSampleData: true);
      await tester.runAsync(
        () => store.signInWithPlayer(playerId: 'p_ak_33', password: 'AK33'),
      );
      final matches = await tester.runAsync(() => store.watchMatches().first);
      final liveMatch =
          matches!.firstWhere((m) => m.status == MatchStatus.live);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supabaseReadyProvider.overrideWithValue(false),
            mockClubStoreProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: LiveScoringScreen(match: liveMatch),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Sample live match starts at 11/0 (0.3 / 20 Ov)
      expect(find.text('11/0'), findsOneWidget);

      // Open Striker bottom sheet (previously caused RenderPhysicalShape error)
      await tester.tap(find.text('Striker *'));
      await tester.pumpAndSettle();
      expect(find.text('Select Striker'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Record a 4
      await tester.tap(find.widgetWithText(FilledButton, '4'));
      await tester.pumpAndSettle();
      expect(find.text('15/0'), findsOneWidget);

      // Record a Wide + 1
      await tester.tap(find.text('Wide'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '1'));
      await tester.pumpAndSettle();
      expect(find.text('17/0'), findsOneWidget);

      // Undo last ball
      await tester.scrollUntilVisible(
        find.text('Undo Last Ball'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Undo Last Ball'));
      await tester.pumpAndSettle();
      expect(find.text('15/0'), findsOneWidget);

      expect(tester.takeException(), isNull);
    });
  });
}
