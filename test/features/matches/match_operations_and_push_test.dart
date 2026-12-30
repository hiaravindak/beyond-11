import 'package:beyond_11/core/mock/mock_club_store.dart';
import 'package:beyond_11/core/mock/mock_repositories.dart';
import 'package:beyond_11/core/notifications/push_notification_service.dart';
import 'package:beyond_11/core/theme/app_theme.dart';
import 'package:beyond_11/features/auth/presentation/providers/auth_providers.dart';
import 'package:beyond_11/features/auth/presentation/screens/login_screen.dart';
import 'package:beyond_11/features/matches/domain/cricket_match.dart';
import 'package:beyond_11/features/scoring/domain/delivery_event.dart';
import 'package:beyond_11/features/scoring/domain/scoring_engine.dart';
import 'package:beyond_11/features/scoring/presentation/screens/live_scoring_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('LoginScreen double-back-to-exit', () {
    testWidgets('first back shows prompt, second back within 2s exits',
        (tester) async {
      var exited = false;
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [supabaseReadyProvider.overrideWithValue(false)],
          child: MaterialApp(
            theme: AppTheme.light,
            home: LoginScreen(onExitApp: () async => exited = true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // First back press -> shows SnackBar, does NOT exit
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Press back again to exit'), findsOneWidget);
      expect(exited, isFalse);

      // Second back press within 2 seconds -> exits
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(exited, isTrue);
    });

    testWidgets('back from password card returns to player selector first',
        (tester) async {
      var exited = false;
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [supabaseReadyProvider.overrideWithValue(false)],
          child: MaterialApp(
            theme: AppTheme.light,
            home: LoginScreen(onExitApp: () async => exited = true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Aravindkumar Sakthivel'));
      await tester.pumpAndSettle();
      expect(find.text('Log In'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('SELECT YOUR IDENTITY'), findsOneWidget);
      expect(exited, isFalse);
    });
  });

  group('Authorised Live Scorer, Opponent Squad & Single-Scorer Lock', () {
    test('assigned scorer can score without Super Admin; unassigned player blocked',
        () async {
      final store = MockClubStore(seedSampleData: true);
      final matchId = await store.createMatch(
        title: 'Scorer Auth Test',
        opponent: 'Spartans XI',
        venue: 'Turf',
        matchDate: DateTime.now().add(const Duration(days: 1)),
        format: MatchFormat.overs20,
        overs: 20,
        createdBy: 'u_ak_33',
        assignedScorerId: 'p_hari_01',
        assignedScorerUserId: 'u_hari_01',
        backupScorerId: 'p_kanth_07',
        backupScorerUserId: 'u_kanth_07',
      );
      final match = (await store.watchMatch(matchId).first)!;

      // Hari (#01) signs in as regular player -> authorised to score, NOT Super Admin
      final hariUser = await store.signInWithPlayer(
        playerId: 'p_hari_01',
        password: 'HARI01',
      );
      expect(hariUser.role.isSuperAdmin, isFalse);
      expect(match.canScore(hariUser), isTrue);

      final claim1 = await store.claimMatchScorer(
        matchId: matchId,
        userId: hariUser.uid,
      );
      expect(claim1.claimed, isTrue);

      // Backup scorer Kanth (#07) cannot steal without force handover
      final kanthUser = await store.signInWithPlayer(
        playerId: 'p_kanth_07',
        password: 'KANTH07',
      );
      final claimBlocked = await store.claimMatchScorer(
        matchId: matchId,
        userId: kanthUser.uid,
      );
      expect(claimBlocked.claimed, isFalse);

      // Explicit handover succeeds
      final claimHandover = await store.claimMatchScorer(
        matchId: matchId,
        userId: kanthUser.uid,
        force: true,
      );
      expect(claimHandover.claimed, isTrue);

      // Unassigned player Navee (#14) cannot score
      final naveeUser = await store.signInWithPlayer(
        playerId: 'p_navee_14',
        password: 'NAVEE14',
      );
      expect(match.canScore(naveeUser), isFalse);
      expect(
        () => store.claimMatchScorer(matchId: matchId, userId: naveeUser.uid),
        throwsStateError,
      );

      // Beyond 11 roster remains strictly 14 players even if opponent players added
      expect((await store.watchPlayers().first).length, 14);
    });

    testWidgets('LiveScoringScreen blocks unassigned player and records dot ball for assigned scorer',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final store = MockClubStore(seedSampleData: true);

      // Unassigned player Navee (#14) tries to open LiveScoringScreen on sample_match_live
      await tester.runAsync(
        () => store.signInWithPlayer(playerId: 'p_navee_14', password: 'NAVEE14'),
      );
      final matches = await tester.runAsync(() => store.watchMatches().first);
      final liveMatch =
          matches!.firstWhere((m) => m.status == MatchStatus.live);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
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
      expect(find.textContaining('not authorised to score'), findsOneWidget);

      // Super Admin AK (#33) records a dot ball (0) -> legalBalls increments from 3 to 4
      await tester.runAsync(
        () => store.signInWithPlayer(playerId: 'p_ak_33', password: 'AK33'),
      );
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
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

      final dotButton = find.widgetWithText(FilledButton, '0');
      await tester.ensureVisible(dotButton);
      await tester.pumpAndSettle();
      await tester.tap(dotButton);
      await tester.pumpAndSettle();

      // Score stays 11/0, overs advance from 0.3 to 0.4!
      expect(find.text('11/0'), findsOneWidget);
      expect(find.text('(0.4 / 20 Ov)'), findsOneWidget);
    });

    test('dot ball is explicitly recorded as DeliveryEvent with shortBadge "•"',
        () {
      final dot = DeliveryEvent(
        id: 'm_inn1_seq1',
        matchId: 'm',
        inningsNumber: 1,
        sequenceNumber: 1,
        strikerId: 'p1',
        strikerName: 'HARI',
        nonStrikerId: 'p2',
        nonStrikerName: 'NAVEE',
        bowlerId: 'b1',
        bowlerName: 'Bowler',
        runsOffBat: 0,
        createdAt: DateTime.now(),
      );
      expect(dot.isLegalDelivery, isTrue);
      expect(dot.shortBadge, '•');

      final inn = ScoringEngine.computeInnings(
        inningsNumber: 1,
        battingTeamName: 'BEYOND 11',
        bowlingTeamName: 'Opp',
        maxOvers: 20,
        events: [dot],
      );
      expect(inn.legalBalls, 1);
      expect(inn.totalRuns, 0);
      expect(inn.oversString, '0.1');
    });
  });

  group('PushNotificationService, Preferences & Routing', () {
    test('prevents per-ball push spam and resolves tap destinations', () async {
      const prefs = NotificationPreferences(matchLive: false);
      expect(prefs.allows(PushNotificationEventType.deliveryBall), isFalse);
      expect(prefs.allows(PushNotificationEventType.matchLive), isFalse);
      expect(prefs.allows(PushNotificationEventType.matchResult), isTrue);

      expect(
        resolveNotificationDestination(
          type: 'match_result',
          referenceId: 'm1',
        ).destination,
        NotificationDestination.matchScorecard,
      );
      expect(
        resolveNotificationDestination(
          type: 'announcement',
          referenceId: 'a1',
        ).destination,
        NotificationDestination.announcements,
      );
      expect(
        resolveNotificationDestination(
          type: 'profile_review',
          referenceId: 'r1',
        ).destination,
        NotificationDestination.profile,
      );

      final repo = MockPushNotificationRepository();
      await repo.registerDeviceToken(userId: 'u1', token: 'tok_1');
      expect(repo.activeTokensFor('u1'), {'tok_1'});
      await repo.unlinkDeviceTokens(userId: 'u1');
      expect(repo.activeTokensFor('u1'), isEmpty);
    });
  });
}
