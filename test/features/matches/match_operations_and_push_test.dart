import 'dart:async';

import 'package:beyond_11/core/mock/mock_club_store.dart';
import 'package:beyond_11/core/mock/mock_repositories.dart';
import 'package:beyond_11/core/notifications/push_notification_service.dart';
import 'package:beyond_11/core/storage/storage_url_service.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:beyond_11/core/theme/app_theme.dart';
import 'package:beyond_11/features/auth/data/auth_repository.dart';
import 'package:beyond_11/features/players/data/supabase_player_repository.dart';
import 'package:beyond_11/features/players/domain/profile_edit_request.dart';
import 'package:beyond_11/features/auth/domain/app_user.dart';
import 'package:beyond_11/features/auth/domain/user_role.dart';
import 'package:beyond_11/features/auth/presentation/providers/auth_providers.dart';
import 'package:beyond_11/features/auth/presentation/screens/login_screen.dart';
import 'package:beyond_11/features/players/domain/player_profile.dart';
import 'package:beyond_11/features/matches/data/match_repository.dart';
import 'package:beyond_11/features/matches/data/supabase_match_repository.dart';
import 'package:beyond_11/features/matches/domain/cricket_match.dart';
import 'package:beyond_11/features/matches/presentation/providers/match_providers.dart';
import 'package:beyond_11/features/notifications/data/notification_repository.dart';
import 'package:beyond_11/features/notifications/domain/app_notification.dart';
import 'package:beyond_11/features/notifications/presentation/providers/notification_providers.dart';
import 'package:beyond_11/features/notifications/presentation/screens/notifications_screen.dart';
import 'package:beyond_11/features/players/data/player_repository.dart';
import 'package:beyond_11/features/players/presentation/providers/player_providers.dart';
import 'package:beyond_11/features/scoring/domain/delivery_event.dart';
import 'package:beyond_11/features/scoring/domain/scoring_engine.dart';
import 'package:beyond_11/features/scoring/presentation/screens/live_scoring_screen.dart';
import 'package:beyond_11/main.dart'
    show Beyond11App, isRouterReadyForNotificationTap;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockMatchRepo extends Mock implements MatchRepository {}

class _MockAuthRepo extends Mock implements AuthRepository {}

class _MockPushRepo extends Mock implements PushNotificationRepository {}

class _MockSupabaseClient extends Mock implements SupabaseClient {}

class _MockFunctionsClient extends Mock implements FunctionsClient {}

class _MockStorageUrlService extends Mock implements StorageUrlService {}

class _MockPlayerRepo extends Mock implements PlayerRepository {}

class _FakeTransformBuilder<T> extends Fake
    implements PostgrestTransformBuilder<T> {
  _FakeTransformBuilder(this._value);
  final T _value;

  @override
  Future<R> then<R>(
    FutureOr<R> Function(T value) onValue, {
    Function? onError,
  }) {
    return Future<T>.value(_value).then(onValue, onError: onError);
  }
}

class _FakeFilterBuilder extends Fake
    implements PostgrestFilterBuilder<List<Map<String, dynamic>>> {
  _FakeFilterBuilder({this.singleRow});
  final Map<String, dynamic>? singleRow;

  @override
  PostgrestFilterBuilder<List<Map<String, dynamic>>> eq(
    String column,
    Object value,
  ) =>
      this;

  @override
  PostgrestTransformBuilder<Map<String, dynamic>?> maybeSingle() =>
      _FakeTransformBuilder<Map<String, dynamic>?>(singleRow);

  @override
  Future<R> then<R>(
    FutureOr<R> Function(List<Map<String, dynamic>> value) onValue, {
    Function? onError,
  }) {
    return Future<List<Map<String, dynamic>>>.value(const [])
        .then(onValue, onError: onError);
  }
}

class _FakeQueryBuilder extends Fake implements SupabaseQueryBuilder {
  _FakeQueryBuilder({this.singleRow, this.onSelect});
  final Map<String, dynamic>? singleRow;
  final void Function(String columns)? onSelect;

  @override
  PostgrestFilterBuilder<List<Map<String, dynamic>>> select([
    String columns = '*',
  ]) {
    onSelect?.call(columns);
    return _FakeFilterBuilder(singleRow: singleRow);
  }
}

class _FakeRpcBuilder extends Fake implements PostgrestFilterBuilder<dynamic> {
  @override
  Future<R> then<R>(
    FutureOr<R> Function(dynamic value) onValue, {
    Function? onError,
  }) {
    return Future<dynamic>.value(null).then(onValue, onError: onError);
  }
}

class _FakeFcmAdapter implements FcmMessagingAdapter {
  AuthorizationStatus permissionStatus = AuthorizationStatus.authorized;
  String? currentToken = 'fcm_tok_initial';
  RemoteMessage? initialMessage;

  final tokenRefreshCtrl = StreamController<String>.broadcast();
  final onMessageCtrl = StreamController<RemoteMessage>.broadcast();
  final onOpenedAppCtrl = StreamController<RemoteMessage>.broadcast();

  @override
  Future<AuthorizationStatus> requestPermission() async => permissionStatus;

  @override
  Future<String?> getToken() async => currentToken;

  @override
  Stream<String> get onTokenRefresh => tokenRefreshCtrl.stream;

  @override
  Stream<RemoteMessage> get onMessage => onMessageCtrl.stream;

  @override
  Stream<RemoteMessage> get onMessageOpenedApp => onOpenedAppCtrl.stream;

  @override
  Future<RemoteMessage?> getInitialMessage() async => initialMessage;

  Future<void> close() async {
    await tokenRefreshCtrl.close();
    await onMessageCtrl.close();
    await onOpenedAppCtrl.close();
  }
}

class _MockNotificationRepository extends Mock
    implements NotificationRepository {}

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

    testWidgets(
        'LiveScoringScreen claims match once for assigned non-admin scorer, blocks second active scorer, and allows Super Admin forced handover',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final store = MockClubStore(seedSampleData: true);
      final matches = await tester.runAsync(() => store.watchMatches().first);
      final liveMatch =
          matches!.firstWhere((m) => m.status == MatchStatus.live);

      // Assign KANTH (#07) as primary scorer and NAVEE (#14) as backup scorer
      await tester.runAsync(
        () => store.assignMatchScorer(
          matchId: liveMatch.id,
          assignedScorerId: 'p_kanth_07',
          assignedScorerUserId: 'u_kanth_07',
          backupScorerId: 'p_navee_14',
          backupScorerUserId: 'u_navee_14',
        ),
      );

      // 1. Assigned non-admin scorer KANTH (#07) opens LiveScoringScreen -> claims automatically
      await tester.runAsync(
        () => store.signInWithPlayer(playerId: 'p_kanth_07', password: 'KANTH07'),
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

      // Scoring console is accessible and activeScorerUserId is now u_kanth_07
      expect(find.text('11/0'), findsOneWidget);
      final afterClaim = (await tester.runAsync(() => store.watchMatches().first))!
          .firstWhere((m) => m.id == liveMatch.id);
      expect(afterClaim.activeScorerUserId, 'u_kanth_07');

      // Unmount KANTH's local screen first (simulating KANTH holding the
      // active claim on a separate device), then lock the match as KANTH.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();

      await tester.runAsync(
        () => store.claimMatchScorer(
          matchId: liveMatch.id,
          userId: 'u_kanth_07',
        ),
      );
      await tester.runAsync(
        () => store.signInWithPlayer(playerId: 'p_navee_14', password: 'NAVEE14'),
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
            home: LiveScoringScreen(match: afterClaim),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Another authorised scorer is currently active on this match.'),
        findsOneWidget,
      );
      expect(find.text('Force Handover (Admin)'), findsNothing);
      expect(find.text('11/0'), findsNothing);

      // 3. Super Admin AK (#33) opens LiveScoringScreen -> sees Force Handover (Admin) and takes over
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
            home: LiveScoringScreen(match: afterClaim),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Force Handover (Admin)'), findsOneWidget);
      await tester.tap(find.text('Force Handover (Admin)'));
      await tester.pumpAndSettle();

      expect(find.text('11/0'), findsOneWidget);
      final afterHandover =
          (await tester.runAsync(() => store.watchMatches().first))!
              .firstWhere((m) => m.id == liveMatch.id);
      expect(afterHandover.activeScorerUserId, 'u_ak_33');
    });

    test('MockClubStore renewMatchScorerClaim & releaseMatchScorer enforce ownership',
        () async {
      final store = MockClubStore(seedSampleData: true);
      final matches = await store.watchMatches().first;
      final liveMatch = matches.firstWhere((m) => m.status == MatchStatus.live);

      await store.signInWithPlayer(playerId: 'p_ak_33', password: 'AK33');
      await store.assignMatchScorer(
        matchId: liveMatch.id,
        assignedScorerId: 'p_kanth_07',
        assignedScorerUserId: 'u_kanth_07',
        backupScorerId: 'p_navee_14',
        backupScorerUserId: 'u_navee_14',
      );

      await store.signInWithPlayer(playerId: 'p_kanth_07', password: 'KANTH07');
      final claim = await store.claimMatchScorer(
        matchId: liveMatch.id,
        userId: 'u_kanth_07',
      );
      expect(claim.claimed, isTrue);

      // Active scorer renews; non-active scorer cannot renew or release
      expect(
        await store.renewMatchScorerClaim(
          matchId: liveMatch.id,
          userId: 'u_kanth_07',
        ),
        isTrue,
      );
      expect(
        await store.renewMatchScorerClaim(
          matchId: liveMatch.id,
          userId: 'u_navee_14',
        ),
        isFalse,
      );
      expect(
        await store.releaseMatchScorer(
          matchId: liveMatch.id,
          userId: 'u_navee_14',
        ),
        isFalse,
      );

      // Active scorer releases cleanly -> backup scorer can now claim
      expect(
        await store.releaseMatchScorer(
          matchId: liveMatch.id,
          userId: 'u_kanth_07',
        ),
        isTrue,
      );
      await store.signInWithPlayer(playerId: 'p_navee_14', password: 'NAVEE14');
      final backupClaim = await store.claimMatchScorer(
        matchId: liveMatch.id,
        userId: 'u_navee_14',
      );
      expect(backupClaim.claimed, isTrue);
    });

    testWidgets(
        'LiveScoringScreen renews on app resume, recovers from expired claim, tolerates network error, and releases only own claim on exit',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final store = MockClubStore(seedSampleData: true);
      final matches = await tester.runAsync(() => store.watchMatches().first);
      final liveMatch =
          matches!.firstWhere((m) => m.status == MatchStatus.live);
      await tester.runAsync(
        () => store.signInWithPlayer(playerId: 'p_ak_33', password: 'AK33'),
      );

      final mockRepo = _MockMatchRepo();
      when(() => mockRepo.watchMatch(liveMatch.id))
          .thenAnswer((_) => Stream.value(liveMatch));
      when(
        () => mockRepo.claimMatchScorer(
          matchId: liveMatch.id,
          userId: 'u_ak_33',
          force: false,
        ),
      ).thenAnswer(
        (_) async => const ScorerClaimResult(
          claimed: true,
          activeScorerUserId: 'u_ak_33',
        ),
      );

      // 1. Transient network error during renewal keeps scoring active
      when(
        () => mockRepo.renewMatchScorerClaim(
          matchId: liveMatch.id,
          userId: 'u_ak_33',
        ),
      ).thenThrow(Exception('Temporary offline'));
      when(
        () => mockRepo.releaseMatchScorer(
          matchId: liveMatch.id,
          userId: 'u_ak_33',
        ),
      ).thenAnswer((_) async => true);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            supabaseReadyProvider.overrideWithValue(false),
            mockClubStoreProvider.overrideWithValue(store),
            matchRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: LiveScoringScreen(match: liveMatch),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('11/0'), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('11/0'), findsOneWidget);
      verify(
        () => mockRepo.renewMatchScorerClaim(
          matchId: liveMatch.id,
          userId: 'u_ak_33',
        ),
      ).called(1);

      // 2. Expired claim on resume locks scoring and allows Retry recovery
      when(
        () => mockRepo.renewMatchScorerClaim(
          matchId: liveMatch.id,
          userId: 'u_ak_33',
        ),
      ).thenAnswer((_) async => false);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Your scoring claim expired or was handed over. Tap Retry to re-claim.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('11/0'), findsOneWidget);

      // 3. Intentional exit (dispose) releases own claim exactly once
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      verify(
        () => mockRepo.releaseMatchScorer(
          matchId: liveMatch.id,
          userId: 'u_ak_33',
        ),
      ).called(1);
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

    test(
        'FcmClientService registers token, handles refresh, deduplicates foreground/tap, and cleans up on account switch/logout',
        () async {
      final repo = MockPushNotificationRepository();
      final adapter = _FakeFcmAdapter();
      adapter.initialMessage = const RemoteMessage(
        messageId: 'msg_init_1',
        data: {'type': 'announcement', 'reference_id': 'ann_42'},
      );

      final service = FcmClientService(
        repository: repo,
        messaging: adapter,
        platform: 'android',
      );

      final foregroundMessages = <RemoteMessage>[];
      final taps = <NotificationTapDestination>[];

      await service.initializeForUser(
        'u_ak_33',
        onForegroundMessage: foregroundMessages.add,
        onNotificationTap: taps.add,
      );

      // Initial token + terminated-launch tap handled
      expect(repo.activeTokensFor('u_ak_33'), {'fcm_tok_initial'});
      expect(taps.length, 1);
      expect(taps.first.destination, NotificationDestination.announcements);
      expect(taps.first.referenceId, 'ann_42');

      // Token refresh registers new token for u_ak_33
      adapter.tokenRefreshCtrl.add('fcm_tok_refreshed');
      await Future<void>.delayed(Duration.zero);
      expect(
        repo.activeTokensFor('u_ak_33'),
        {'fcm_tok_initial', 'fcm_tok_refreshed'},
      );

      // Foreground duplicate messageId is ignored
      const fgMsg = RemoteMessage(
        messageId: 'msg_fg_1',
        data: {'type': 'match_live', 'reference_id': 'm_9'},
      );
      adapter.onMessageCtrl.add(fgMsg);
      adapter.onMessageCtrl.add(fgMsg);
      await Future<void>.delayed(Duration.zero);
      expect(foregroundMessages.length, 1);

      // Account switch / logout unlinks u_ak_33 and registers u_kanth_07
      await service.unlinkForUser('u_ak_33');
      expect(repo.activeTokensFor('u_ak_33'), isEmpty);

      adapter.currentToken = 'fcm_tok_kanth';
      await service.initializeForUser(
        'u_kanth_07',
        onForegroundMessage: foregroundMessages.add,
        onNotificationTap: taps.add,
      );
      expect(repo.activeTokensFor('u_kanth_07'), {'fcm_tok_kanth'});

      await service.dispose();
      await adapter.close();
    });

    test('FcmClientService skips registration when permission is denied',
        () async {
      final repo = MockPushNotificationRepository();
      final adapter = _FakeFcmAdapter()
        ..permissionStatus = AuthorizationStatus.denied;
      final service = FcmClientService(
        repository: repo,
        messaging: adapter,
        platform: 'android',
      );

      await service.initializeForUser('u_ak_33');
      expect(repo.activeTokensFor('u_ak_33'), isEmpty);

      await service.dispose();
      await adapter.close();
    });

    test(
        'same-device account switch transfers physical token ownership and removes previous owner',
        () async {
      final repo = MockPushNotificationRepository();
      const sharedToken = 'shared_device_fcm_token';

      await repo.registerDeviceToken(userId: 'u_ak_33', token: sharedToken);
      expect(repo.activeTokensFor('u_ak_33'), {sharedToken});

      // Even if u_ak_33 logged out offline without unlinking, u_kanth_07
      // registering the same physical token transfers ownership cleanly.
      await repo.registerDeviceToken(userId: 'u_kanth_07', token: sharedToken);
      expect(repo.activeTokensFor('u_ak_33'), isEmpty);
      expect(repo.activeTokensFor('u_kanth_07'), {sharedToken});
    });

    test(
        'AuthController.signOut unlinks FCM token before Supabase signOut and still succeeds if unlink fails offline',
        () async {
      final callOrder = <String>[];
      final mockAuthRepo = _MockAuthRepo();
      final mockPushRepo = _MockPushRepo();
      final adapter = _FakeFcmAdapter()..currentToken = 'tok_ak';
      final fcmService = FcmClientService(
        repository: mockPushRepo,
        messaging: adapter,
        platform: 'android',
      );

      when(
        () => mockPushRepo.registerDeviceToken(
          userId: 'u_ak_33',
          token: 'tok_ak',
          platform: 'android',
          provider: 'fcm',
        ),
      ).thenAnswer((_) async {});
      when(() => mockPushRepo.unlinkDeviceTokens(userId: 'u_ak_33'))
          .thenAnswer((_) async {
        callOrder.add('unlink');
      });
      when(() => mockAuthRepo.signOut()).thenAnswer((_) async {
        callOrder.add('signOut');
      });

      const user = AppUser(
        uid: 'u_ak_33',
        email: 'ak@beyond11.com',
        displayName: 'AK',
        role: UserRole.superAdmin,
      );

      final container = ProviderContainer(
        overrides: [
          supabaseReadyProvider.overrideWithValue(true),
          authRepositoryProvider.overrideWithValue(mockAuthRepo),
          authStateProvider.overrideWith((ref) => Stream.value(user)),
          fcmClientServiceProvider.overrideWithValue(fcmService),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await adapter.close();
      });

      container.listen(authStateProvider, (_, _) {});
      await container.read(authStateProvider.future);
      await fcmService.initializeForUser('u_ak_33');

      await container.read(authControllerProvider.notifier).signOut();
      expect(callOrder, ['unlink', 'signOut']);

      // Offline unlink failure must still allow signOut to complete
      final callOrderOffline = <String>[];
      final fcmService2 = FcmClientService(
        repository: mockPushRepo,
        messaging: adapter,
        platform: 'android',
      );
      when(() => mockPushRepo.unlinkDeviceTokens(userId: 'u_ak_33'))
          .thenThrow(Exception('Offline'));
      when(() => mockAuthRepo.signOut()).thenAnswer((_) async {
        callOrderOffline.add('signOut');
      });

      final container2 = ProviderContainer(
        overrides: [
          supabaseReadyProvider.overrideWithValue(true),
          authRepositoryProvider.overrideWithValue(mockAuthRepo),
          authStateProvider.overrideWith((ref) => Stream.value(user)),
          fcmClientServiceProvider.overrideWithValue(fcmService2),
        ],
      );
      addTearDown(container2.dispose);
      container2.listen(authStateProvider, (_, _) {});
      await container2.read(authStateProvider.future);

      await container2.read(authControllerProvider.notifier).signOut();
      expect(callOrderOffline, ['signOut']);
    });

    test('admin_alert is eligible for device push and routes to adminProfileRequests', () {
      expect(PushNotificationEventType.adminAlert.isEligibleForDevicePush, isTrue);
      final dest = resolveNotificationDestination(
        type: 'admin_alert',
        referenceId: 'req-123',
      );
      expect(dest.destination, NotificationDestination.adminProfileRequests);
      expect(dest.referenceId, 'req-123');
    });

    test('MockNotificationRepository.markAllAsRead marks all unread notifications read', () async {
      final store = MockClubStore(seedSampleData: true);
      final repo = MockNotificationRepository(store);
      await store.signInWithPlayer(playerId: 'p_kanth_07', password: 'KANTH07');
      final kanth = (await store.watchPlayers().first)
          .firstWhere((p) => p.id == 'p_kanth_07');
      await store.submitProfileEditRequest(
        currentProfile: kanth,
        currentContact: const PrivatePlayerContact(),
        proposedChanges: const {'inspiration': 'MSD'},
      );
      final req = (await store.watchAllEditRequests().first).first;
      await store.signInWithPlayer(playerId: 'p_ak_33', password: 'AK33');
      await store.reviewProfileEditRequest(
        requestId: req.id,
        decision: EditRequestStatus.approved,
      );

      final recipientUid = req.requestedByUserId!;
      final before = await repo.watchUserNotifications(recipientUid).first;
      expect(before.any((n) => !n.isRead), isTrue);

      await repo.markAllAsRead(recipientUid);
      final after = await repo.watchUserNotifications(recipientUid).first;
      expect(after.every((n) => n.isRead), isTrue);
    });

    test('resolveNotificationDestination handles all types and missing referenceId safely', () {
      expect(
        resolveNotificationDestination(type: 'match_scheduled', referenceId: 'm1'),
        (destination: NotificationDestination.matchDetail, referenceId: 'm1'),
      );
      expect(
        resolveNotificationDestination(type: 'match_scheduled', referenceId: null),
        (destination: NotificationDestination.notificationsCenter, referenceId: null),
      );
      expect(
        resolveNotificationDestination(type: 'match_result', referenceId: 'm2'),
        (destination: NotificationDestination.matchScorecard, referenceId: 'm2'),
      );
      expect(
        resolveNotificationDestination(type: 'announcement', referenceId: 'a1'),
        (destination: NotificationDestination.announcements, referenceId: 'a1'),
      );
      expect(
        resolveNotificationDestination(type: 'profile_review', referenceId: 'r1'),
        (destination: NotificationDestination.profile, referenceId: 'r1'),
      );
    });

    testWidgets('NotificationsScreen shows unread count, Mark all read, and taps mark read',
        (tester) async {
      final mockRepo = _MockNotificationRepository();
      const user = AppUser(
        uid: 'u_ak_33',
        email: 'ak@beyond11.com',
        displayName: 'AK',
        role: UserRole.superAdmin,
        jerseyNumber: 33,
      );

      when(() => mockRepo.watchUserNotifications('u_ak_33')).thenAnswer(
        (_) => Stream.value([
          AppNotification(
            id: 'n1',
            recipientId: user.uid,
            title: 'New Match Scheduled',
            body: 'BEYOND 11 vs Strikers',
            type: 'match_scheduled',
            requestId: 'm_1',
            isRead: false,
            createdAt: DateTime(2026, 12, 30, 10, 0),
          ),
        ]),
      );
      when(() => mockRepo.markAllAsRead('u_ak_33')).thenAnswer((_) async {});

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authStateProvider.overrideWith((_) => Stream.value(user)),
            notificationRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const NotificationsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('New Match Scheduled'), findsOneWidget);
      expect(find.text('Mark all read'), findsOneWidget);

      await tester.tap(find.text('Mark all read'));
      await tester.pumpAndSettle();

      verify(() => mockRepo.markAllAsRead('u_ak_33')).called(1);
    });

    test('multiple devices belonging to one Super Admin remain active until unlinked', () async {
      final repo = MockPushNotificationRepository();
      await repo.registerDeviceToken(userId: 'u_ak_33', token: 'ak_device_1');
      await repo.registerDeviceToken(userId: 'u_ak_33', token: 'ak_device_2');

      expect(repo.activeTokensFor('u_ak_33'), {'ak_device_1', 'ak_device_2'});

      await repo.unlinkDeviceTokens(userId: 'u_ak_33');
      expect(repo.activeTokensFor('u_ak_33'), isEmpty);
    });

    test('missing or empty FCM token skips registration safely and recovers on refresh or re-init', () async {
      final repo = MockPushNotificationRepository();
      final adapter = _FakeFcmAdapter()..currentToken = null;
      final service = FcmClientService(
        repository: repo,
        messaging: adapter,
        platform: 'android',
      );

      await service.initializeForUser('u_ak_33');
      expect(repo.activeTokensFor('u_ak_33'), isEmpty);

      // Re-initializing for same user retries because no token was registered yet.
      adapter.currentToken = 'ak_recovered_token';
      await service.initializeForUser('u_ak_33');
      expect(repo.activeTokensFor('u_ak_33'), {'ak_recovered_token'});

      await service.dispose();
      await adapter.close();
    });

    test('retries transient token registration failure on subsequent refresh event', () async {
      final mockPushRepo = _MockPushRepo();
      var attempts = 0;
      when(
        () => mockPushRepo.registerDeviceToken(
          userId: 'u_ak_33',
          token: any(named: 'token'),
          platform: 'android',
          provider: 'fcm',
        ),
      ).thenAnswer((_) async {
        attempts++;
        if (attempts == 1) {
          throw Exception('Transient network error');
        }
      });

      final adapter = _FakeFcmAdapter()..currentToken = 'tok_1';
      final service = FcmClientService(
        repository: mockPushRepo,
        messaging: adapter,
        platform: 'android',
      );

      // First attempt fails transiently; initializeForUser does not throw.
      await service.initializeForUser('u_ak_33');
      expect(attempts, 1);

      // Subsequent token refresh succeeds.
      adapter.tokenRefreshCtrl.add('tok_2');
      await Future<void>.delayed(Duration.zero);
      expect(attempts, 2);

      await service.dispose();
      await adapter.close();
    });

    test('routes foreground, background, and terminated notification taps and checks router readiness', () async {
      final repo = MockPushNotificationRepository();
      final adapter = _FakeFcmAdapter()
        ..initialMessage = const RemoteMessage(
          messageId: 'term_1',
          data: {'type': 'admin_alert', 'reference_id': 'req_99'},
        );
      final service = FcmClientService(
        repository: repo,
        messaging: adapter,
        platform: 'android',
      );

      final fg = <RemoteMessage>[];
      final taps = <NotificationTapDestination>[];

      await service.initializeForUser(
        'u_ak_33',
        onForegroundMessage: fg.add,
        onNotificationTap: taps.add,
      );

      // Background tap (onMessageOpenedApp)
      adapter.onOpenedAppCtrl.add(const RemoteMessage(
        messageId: 'bg_1',
        data: {'type': 'match_result', 'reference_id': 'm_55'},
      ));
      // Duplicate background tap with same messageId is ignored
      adapter.onOpenedAppCtrl.add(const RemoteMessage(
        messageId: 'bg_1',
        data: {'type': 'match_result', 'reference_id': 'm_55'},
      ));
      // Foreground message
      adapter.onMessageCtrl.add(const RemoteMessage(
        messageId: 'fg_1',
        data: {'type': 'match_scheduled', 'reference_id': 'm_56'},
      ));
      await Future<void>.delayed(Duration.zero);

      expect(taps.length, 2);
      expect(taps[0].destination, NotificationDestination.adminProfileRequests);
      expect(taps[1].destination, NotificationDestination.matchScorecard);
      expect(fg.length, 1);

      // Router readiness guard prevents pushing over splash/login/verify routes
      expect(isRouterReadyForNotificationTap('/'), isFalse);
      expect(isRouterReadyForNotificationTap('/login'), isFalse);
      expect(isRouterReadyForNotificationTap('/verify-account'), isFalse);
      expect(isRouterReadyForNotificationTap('/setup-required'), isFalse);
      expect(isRouterReadyForNotificationTap('/admin'), isTrue);
      expect(isRouterReadyForNotificationTap('/home'), isTrue);

      await service.dispose();
      await adapter.close();
    });

    test('reviewProfileEditRequest selects requested_by_user_id and targets requester for push', () async {
      final client = _MockSupabaseClient();
      final functions = _MockFunctionsClient();
      final storage = _MockStorageUrlService();
      String? selectedColumns;

      when(() => client.from('profile_edit_requests')).thenAnswer(
        (_) => _FakeQueryBuilder(
          singleRow: const {
            'player_id': 'p_kanth_07',
            'requested_by_user_id': 'u_kanth_07',
            'status': 'pending',
            'changes': {'inspiration': 'MSD'},
            'previous_values': {'inspiration': 'Sachin'},
          },
          onSelect: (cols) => selectedColumns = cols,
        ),
      );
      when(
        () => client.rpc(
          'review_profile_edit_request',
          params: any(named: 'params'),
        ),
      ).thenAnswer((_) => _FakeRpcBuilder());
      when(() => client.functions).thenReturn(functions);
      when(
        () => functions.invoke(
          'send-push-notification',
          body: any(named: 'body'),
        ),
      ).thenAnswer((_) async => FunctionResponse(status: 200, data: {}));

      final repo = SupabasePlayerRepository(client: client, storage: storage);
      await repo.reviewProfileEditRequest(
        requestId: 'req_123',
        decision: EditRequestStatus.approved,
      );

      expect(selectedColumns, contains('requested_by_user_id'));
      final captured = verify(
        () => functions.invoke(
          'send-push-notification',
          body: captureAny(named: 'body'),
        ),
      ).captured.single as Map<String, dynamic>;

      expect(captured['recipient_user_ids'], ['u_kanth_07']);
      expect(captured['type'], 'profile_review');
      expect(captured['reference_id'], 'req_123');
      expect(captured['idempotency_key'], 'profile_review:req_123:approved');
    });

    test('notification failure does not break reviewProfileEditRequest', () async {
      final client = _MockSupabaseClient();
      final functions = _MockFunctionsClient();
      final storage = _MockStorageUrlService();

      when(() => client.from('profile_edit_requests')).thenAnswer(
        (_) => _FakeQueryBuilder(
          singleRow: const {
            'player_id': 'p_kanth_07',
            'requested_by_user_id': 'u_kanth_07',
            'status': 'pending',
            'changes': {'inspiration': 'MSD'},
            'previous_values': {'inspiration': 'Sachin'},
          },
        ),
      );
      when(
        () => client.rpc(
          'review_profile_edit_request',
          params: any(named: 'params'),
        ),
      ).thenAnswer((_) => _FakeRpcBuilder());
      when(() => client.functions).thenReturn(functions);
      when(
        () => functions.invoke(
          'send-push-notification',
          body: any(named: 'body'),
        ),
      ).thenThrow(const FunctionException(status: 403, details: 'Forbidden'));

      final repo = SupabasePlayerRepository(client: client, storage: storage);
      // Must complete normally without throwing even when push fails.
      await repo.reviewProfileEditRequest(
        requestId: 'req_403',
        decision: EditRequestStatus.rejected,
        rejectionReason: 'Invalid photo',
      );

      verify(
        () => functions.invoke(
          'send-push-notification',
          body: any(named: 'body'),
        ),
      ).called(1); // 4xx must not retry.
    });

    test('invokePushNotificationSafely retries once on transient 5xx when idempotency_key is set', () async {
      final client = _MockSupabaseClient();
      final functions = _MockFunctionsClient();
      var attempts = 0;

      when(() => client.functions).thenReturn(functions);
      when(
        () => functions.invoke(
          'send-push-notification',
          body: any(named: 'body'),
        ),
      ).thenAnswer((_) async {
        attempts++;
        if (attempts == 1) {
          throw const FunctionException(status: 502, details: 'Bad Gateway');
        }
        return FunctionResponse(status: 200, data: {'sent': 1});
      });

      final ok = await invokePushNotificationSafely(
        client,
        contextLabel: 'test_retry',
        retryDelay: Duration.zero,
        body: const {
          'type': 'match_scheduled',
          'title': 'Test',
          'body': 'Body',
          'idempotency_key': 'match_scheduled:m1',
        },
      );

      expect(ok, isTrue);
      expect(attempts, 2);

      // Without idempotency_key, transient failure is not retried.
      attempts = 0;
      final okNoKey = await invokePushNotificationSafely(
        client,
        contextLabel: 'test_no_key',
        retryDelay: Duration.zero,
        body: const {
          'type': 'match_scheduled',
          'title': 'Test',
          'body': 'Body',
        },
      );
      expect(okNoKey, isFalse);
      expect(attempts, 1);
    });

    test('buildMatchNotificationIdempotencyKey produces stable keys across equivalent updates', () {
      final dt1 = DateTime.utc(2027, 1, 15, 9, 30);
      final dt2 = DateTime.utc(2027, 1, 15, 9, 30);
      final dtDifferent = DateTime.utc(2027, 1, 16, 9, 30);

      final k1 = buildMatchNotificationIdempotencyKey(
        kind: 'match_updated',
        matchId: 'm_101',
        matchDateUtc: dt1,
        venue: '  Chinnaswamy Ground  ',
      );
      final k2 = buildMatchNotificationIdempotencyKey(
        kind: 'match_updated',
        matchId: 'm_101',
        matchDateUtc: dt2,
        venue: 'chinnaswamy ground',
      );
      final kDiffVenue = buildMatchNotificationIdempotencyKey(
        kind: 'match_updated',
        matchId: 'm_101',
        matchDateUtc: dt1,
        venue: 'Turf Arena',
      );
      final kDiffDate = buildMatchNotificationIdempotencyKey(
        kind: 'match_updated',
        matchId: 'm_101',
        matchDateUtc: dtDifferent,
        venue: 'Chinnaswamy Ground',
      );

      expect(k1, k2);
      expect(k1, isNot(kDiffVenue));
      expect(k1, isNot(kDiffDate));
      expect(k1, 'match_updated:m_101:${dt1.millisecondsSinceEpoch}:chinnaswamy%20ground');
    });

    testWidgets('cold-start notification tap routes once after router settles from splash', (tester) async {
      final mockAuthRepo = _MockAuthRepo();
      final mockMatchRepo = _MockMatchRepo();
      final mockPlayerRepo = _MockPlayerRepo();
      final mockNotifRepo = _MockNotificationRepository();
      final mockPushRepo = _MockPushRepo();
      final authCtrl = StreamController<AppUser?>.broadcast();
      addTearDown(authCtrl.close);

      const adminUser = AppUser(
        uid: 'u_ak_33',
        email: 'ak@beyond11.com',
        displayName: 'AK',
        role: UserRole.superAdmin,
        jerseyNumber: 33,
        isAccountStatusVerified: true,
      );

      when(() => mockAuthRepo.authStateChanges()).thenAnswer((_) => authCtrl.stream);
      when(() => mockMatchRepo.watchMatches()).thenAnswer((_) => Stream.value(const []));
      when(() => mockPlayerRepo.watchPlayers()).thenAnswer((_) => Stream.value(const []));
      when(() => mockPlayerRepo.watchAllEditRequests())
          .thenAnswer((_) => Stream.value(const <ProfileEditRequest>[]));
      when(() => mockPlayerRepo.watchAuditLogs()).thenAnswer((_) => Stream.value(const []));
      when(() => mockNotifRepo.watchUserNotifications('u_ak_33'))
          .thenAnswer((_) => Stream.value(const []));
      when(
        () => mockPushRepo.registerDeviceToken(
          userId: any(named: 'userId'),
          token: any(named: 'token'),
          platform: any(named: 'platform'),
          provider: any(named: 'provider'),
        ),
      ).thenAnswer((_) async {});

      final adapter = _FakeFcmAdapter()
        ..initialMessage = const RemoteMessage(
          messageId: 'cold_start_1',
          data: {'type': 'admin_alert', 'reference_id': 'req_99'},
        );
      final fcmService = FcmClientService(
        repository: mockPushRepo,
        messaging: adapter,
        platform: 'android',
      );
      addTearDown(adapter.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supabaseReadyProvider.overrideWithValue(true),
            isMockModeProvider.overrideWithValue(false),
            authRepositoryProvider.overrideWithValue(mockAuthRepo),
            matchRepositoryProvider.overrideWithValue(mockMatchRepo),
            playerRepositoryProvider.overrideWithValue(mockPlayerRepo),
            notificationRepositoryProvider.overrideWithValue(mockNotifRepo),
            fcmClientServiceProvider.overrideWithValue(fcmService),
          ],
          child: const Beyond11App(),
        ),
      );

      // Still on splash while auth restores.
      await tester.pump();

      // Auth resolves; GoRouter redirects / -> /admin and flushes pending tap.
      authCtrl.add(adminUser);
      await tester.pumpAndSettle();

      // ProfileApprovalRequestsScreen should be pushed once.
      expect(find.text('PROFILE APPROVAL REQUESTS'), findsOneWidget);
    });
  });
}
