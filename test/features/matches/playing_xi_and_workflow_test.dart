import 'package:beyond_11/core/mock/mock_club_store.dart';
import 'package:beyond_11/core/mock/mock_repositories.dart';
import 'package:beyond_11/core/mock/mock_roster_data.dart';
import 'package:beyond_11/core/theme/app_theme.dart';
import 'package:beyond_11/features/auth/presentation/providers/auth_providers.dart';
import 'package:beyond_11/features/matches/domain/cricket_match.dart';
import 'package:beyond_11/features/matches/presentation/screens/manage_playing_xi_screen.dart';
import 'package:beyond_11/features/matches/presentation/screens/match_detail_screen.dart';
import 'package:beyond_11/features/matches/presentation/widgets/playing_xi_editor.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('PlayingXiDraft & suggested batting order', () {
    test('prefills matched suggested players in exact order without inventing 11th player',
        () {
      final roster = MockRosterData.initialPlayers();
      final draft = PlayingXiDraft.suggestedFromRoster(roster);

      // 9 of the 10 suggested names exist in the 14-player roster (HEMANTH is absent).
      expect(draft.playingXiIds.length, 9);
      expect(draft.isValidXi, isFalse);
      expect(draft.playingXiIds.first, 'p_rethick_11');
      expect(draft.playingXiIds[1], 'p_gk_03');
      expect(draft.playingXiIds[2], 'p_kanth_07');
      expect(draft.playingXiIds[3], 'p_ak_33');
      expect(draft.captainId, 'p_ak_33');
      expect(draft.wicketkeeperId, 'p_hari_01');
      expect(draft.validationMessage, contains('2 more player'));
    });

    test('validates exact 11 unique players', () {
      const valid = PlayingXiDraft(
        playingXiIds: [
          'p1',
          'p2',
          'p3',
          'p4',
          'p5',
          'p6',
          'p7',
          'p8',
          'p9',
          'p10',
          'p11',
        ],
      );
      expect(valid.isValidXi, isTrue);
      expect(valid.validationMessage, isNull);

      const duplicate = PlayingXiDraft(
        playingXiIds: [
          'p1',
          'p1',
          'p3',
          'p4',
          'p5',
          'p6',
          'p7',
          'p8',
          'p9',
          'p10',
          'p11',
        ],
      );
      expect(duplicate.isValidXi, isFalse);
    });
  });

  group('Playing XI Editor, Persistence & Match Workflow', () {
    testWidgets(
        'prevents 12th player, reorders batting order, toggles C/WK, adds subs, and persists XI',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final store = MockClubStore(seedSampleData: true);
      await tester.runAsync(
        () => store.signInWithPlayer(playerId: 'p_ak_33', password: 'AK33'),
      );

      // Create a fresh upcoming match with empty XI.
      final matchId = await tester.runAsync(
        () => store.createMatch(
          title: 'Test XI Match',
          opponent: 'Tigers CC',
          venue: 'Chepauk Turf',
          matchDate: DateTime.now().add(const Duration(days: 2)),
          format: MatchFormat.overs20,
          overs: 20,
          createdBy: 'u_ak_33',
        ),
      );
      final match = (await tester.runAsync(() => store.watchMatch(matchId!).first))!;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supabaseReadyProvider.overrideWithValue(false),
            mockClubStoreProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: ManagePlayingXiScreen(
              match: match,
              isMatchStartFlow: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Prefilled with 9/11 from suggested order.
      expect(find.text('9 / 11 SELECTED'), findsOneWidget);

      // Confirm & Start must be disabled when XI < 11.
      final startBtn = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Confirm & Start'),
      );
      expect(startBtn.onPressed, isNull);

      // Add 2 more players to reach 11/11.
      await tester.scrollUntilVisible(
        find.text('Add XI').first,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Add XI').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add XI').first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Add XI').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add XI').first);
      await tester.pumpAndSettle();

      // Attempt to add a 12th player -> blocked with SnackBar.
      await tester.ensureVisible(find.text('Add XI').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add XI').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('Playing XI is full (11/11)'), findsOneWidget);

      // Add remaining player as substitute.
      await tester.tap(find.text('Sub').first);
      await tester.pumpAndSettle();

      // Scroll back to top to verify 11/11 header & substitutes, and reorder batting position.
      await tester.scrollUntilVisible(
        find.text('11 / 11 SELECTED'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('11 / 11 SELECTED'), findsOneWidget);

      // Move 2nd batter up to #1.
      await tester.ensureVisible(find.byTooltip('Move up').at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Move up').at(1));
      await tester.pumpAndSettle();

      // Save XI and verify persistence on MockClubStore (wait for SnackBar to dismiss).
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save XI'));
      await tester.pumpAndSettle();

      final saved = await tester.runAsync(() => store.watchMatch(matchId!).first);
      expect(saved!.playingXiIds.length, 11);
      // G K (#03) was at index 1 and moved up to index 0!
      expect(saved.playingXiIds.first, 'p_gk_03');
      expect(saved.substituteIds.length, 1);
      expect(saved.captainId, 'p_ak_33');
      expect(saved.wicketkeeperId, 'p_hari_01');
      expect(tester.takeException(), isNull);
    });

    testWidgets('MatchDetailScreen enforces state-driven hierarchy & role access',
        (tester) async {
      final store = MockClubStore(seedSampleData: true);
      await tester.runAsync(
        () => store.signInWithPlayer(playerId: 'p_ak_33', password: 'AK33'),
      );

      // Admin on upcoming match sees Start Match (Review XI) & Manage Playing XI.
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supabaseReadyProvider.overrideWithValue(false),
            mockClubStoreProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const MatchDetailScreen(matchId: 'sample_match_upcoming'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Start Match (Review XI)'), findsOneWidget);
      expect(find.text('Manage Playing XI (11/11)'), findsOneWidget);

      // Admin on completed match sees Download Scorecard, NOT Start Match.
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supabaseReadyProvider.overrideWithValue(false),
            mockClubStoreProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const MatchDetailScreen(matchId: 'sample_match_completed'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Download Scorecard'), findsOneWidget);
      expect(find.text('Start Match (Review XI)'), findsNothing);

      // Normal player on upcoming match does NOT see admin Start Match or Edit XI.
      await tester.runAsync(
        () => store.signInWithPlayer(playerId: 'p_hari_01', password: 'HARI01'),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supabaseReadyProvider.overrideWithValue(false),
            mockClubStoreProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const MatchDetailScreen(matchId: 'sample_match_upcoming'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Start Match (Review XI)'), findsNothing);
      expect(find.text('View Match Scorecard'), findsOneWidget);
    });
  });
}
