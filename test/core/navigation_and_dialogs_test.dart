import 'dart:async';

import 'package:beyond_11/core/mock/mock_club_store.dart';
import 'package:beyond_11/core/mock/mock_repositories.dart';
import 'package:beyond_11/core/router/app_router.dart';
import 'package:beyond_11/core/theme/app_theme.dart';
import 'package:beyond_11/features/admin/presentation/screens/admin_shell_screen.dart';
import 'package:beyond_11/features/announcements/presentation/providers/announcement_providers.dart';
import 'package:beyond_11/features/auth/data/auth_repository.dart';
import 'package:beyond_11/features/auth/domain/app_user.dart';
import 'package:beyond_11/features/auth/domain/user_role.dart';
import 'package:beyond_11/features/auth/presentation/providers/auth_providers.dart';
import 'package:beyond_11/features/home/presentation/screens/player_shell_screen.dart';
import 'package:beyond_11/features/matches/presentation/providers/match_providers.dart';
import 'package:beyond_11/features/notifications/presentation/providers/notification_providers.dart';
import 'package:beyond_11/features/notifications/presentation/screens/notifications_screen.dart';
import 'package:beyond_11/features/players/presentation/providers/player_providers.dart';
import 'package:beyond_11/features/statistics/presentation/providers/statistics_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockSupabaseAuthRepo extends Mock implements AuthRepository {}

Future<MockClubStore> _signedInStore(
  WidgetTester tester, {
  required String playerId,
  required String password,
  bool seedSampleData = false,
}) async {
  final store = MockClubStore(seedSampleData: seedSampleData);
  await tester.runAsync(
    () => store.signInWithPlayer(playerId: playerId, password: password),
  );
  return store;
}

void main() {
  group('Android back navigation & exit confirmation', () {
    testWidgets('Back navigation from a child screen pops without exit dialog',
        (tester) async {
      var exited = false;
      final store = await _signedInStore(
        tester,
        playerId: 'p_hari_01',
        password: 'HARI01',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supabaseReadyProvider.overrideWithValue(false),
            mockClubStoreProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: PlayerShellScreen(
              onExitApp: () async => exited = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Push a child screen (NotificationsScreen).
      await tester.tap(find.byTooltip('Notifications'));
      await tester.pumpAndSettle();
      expect(find.byType(NotificationsScreen), findsOneWidget);

      // Simulate Android system back.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(NotificationsScreen), findsNothing);
      expect(find.text('Exit BEYOND 11?'), findsNothing);
      expect(exited, isFalse);
    });

    testWidgets(
        'Back navigation at root dashboard shows Exit BEYOND 11? and Cancel keeps dashboard',
        (tester) async {
      var exited = false;
      final store = await _signedInStore(
        tester,
        playerId: 'p_hari_01',
        password: 'HARI01',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supabaseReadyProvider.overrideWithValue(false),
            mockClubStoreProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: PlayerShellScreen(
              onExitApp: () async => exited = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Exit BEYOND 11?'), findsOneWidget);
      expect(
        find.text('Are you sure you want to exit the app?'),
        findsOneWidget,
      );

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text('Exit BEYOND 11?'), findsNothing);
      expect(find.byType(PlayerShellScreen), findsOneWidget);
      expect(exited, isFalse);
    });

    testWidgets('Exit App confirmation invokes exit mechanism', (tester) async {
      var exited = false;
      final store = await _signedInStore(
        tester,
        playerId: 'p_ak_33',
        password: 'AK33',
        seedSampleData: true,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supabaseReadyProvider.overrideWithValue(false),
            mockClubStoreProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: AdminShellScreen(
              onExitApp: () async => exited = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Exit BEYOND 11?'), findsOneWidget);
      await tester.tap(find.text('Exit App'));
      await tester.pumpAndSettle();

      expect(exited, isTrue);
    });
  });

  group('Logout confirmation', () {
    testWidgets('Logout Cancel leaves session and dashboard unchanged',
        (tester) async {
      final store = await _signedInStore(
        tester,
        playerId: 'p_hari_01',
        password: 'HARI01',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supabaseReadyProvider.overrideWithValue(false),
            mockClubStoreProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const PlayerShellScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Sign Out'));
      await tester.pumpAndSettle();

      expect(find.text('Logout?'), findsOneWidget);
      expect(
        find.text('Are you sure you want to log out of BEYOND 11?'),
        findsOneWidget,
      );

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text('Logout?'), findsNothing);
      expect(store.currentUser, isNotNull);
      expect(find.byType(PlayerShellScreen), findsOneWidget);
    });

    testWidgets(
        'Confirmed logout in mock mode signs out to LoginScreen and preserves roster/matches',
        (tester) async {
      final store = await _signedInStore(
        tester,
        playerId: 'p_ak_33',
        password: 'AK33',
        seedSampleData: true,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supabaseReadyProvider.overrideWithValue(false),
            mockClubStoreProvider.overrideWithValue(store),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              final router = ref.watch(appRouterProvider);
              return MaterialApp.router(
                theme: AppTheme.light,
                routerConfig: router,
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AdminShellScreen), findsOneWidget);

      await tester.tap(find.byTooltip('Sign Out'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Logout'));
      await tester.pumpAndSettle();

      expect(store.currentUser, isNull);
      expect(find.text('SELECT YOUR IDENTITY'), findsOneWidget);
      // Persistent data must remain intact.
      expect((await store.watchPlayers().first).length, 14);
      expect((await store.watchMatches().first).length, 3);
    });

    testWidgets('Confirmed logout in Supabase mode calls AuthRepository.signOut',
        (tester) async {
      final mockAuthRepo = _MockSupabaseAuthRepo();
      final authCtrl = StreamController<AppUser?>.broadcast();
      addTearDown(authCtrl.close);

      const player = AppUser(
        uid: 'supa-u1',
        email: 'hari@beyond11.com',
        displayName: 'HARI',
        role: UserRole.player,
        jerseyNumber: 1,
      );

      when(() => mockAuthRepo.authStateChanges()).thenAnswer((_) async* {
        yield player;
        yield* authCtrl.stream;
      });
      when(() => mockAuthRepo.signOut()).thenAnswer((_) async {
        authCtrl.add(null);
      });

      final store = MockClubStore();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supabaseReadyProvider.overrideWithValue(true),
            authRepositoryProvider.overrideWithValue(mockAuthRepo),
            playerRepositoryProvider
                .overrideWithValue(MockPlayerRepository(store)),
            matchRepositoryProvider
                .overrideWithValue(MockMatchRepository(store)),
            announcementRepositoryProvider
                .overrideWithValue(MockAnnouncementRepository(store)),
            statisticsRepositoryProvider
                .overrideWithValue(MockStatisticsRepository(store)),
            notificationRepositoryProvider
                .overrideWithValue(MockNotificationRepository(store)),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const PlayerShellScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Sign Out'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Logout'));
      await tester.pumpAndSettle();

      verify(() => mockAuthRepo.signOut()).called(1);
    });
  });
}
