import 'package:beyond_11/core/theme/app_theme.dart';
import 'package:beyond_11/features/admin/presentation/screens/admin_shell_screen.dart';
import 'package:beyond_11/features/announcements/data/announcement_repository.dart';
import 'package:beyond_11/features/announcements/domain/announcement.dart';
import 'package:beyond_11/features/announcements/presentation/providers/announcement_providers.dart';
import 'package:beyond_11/features/auth/data/auth_repository.dart';
import 'package:beyond_11/features/auth/domain/app_user.dart';
import 'package:beyond_11/features/auth/domain/user_role.dart';
import 'package:beyond_11/features/auth/presentation/providers/auth_providers.dart';
import 'package:beyond_11/features/auth/presentation/screens/login_screen.dart';
import 'package:beyond_11/features/home/presentation/screens/player_shell_screen.dart';
import 'package:beyond_11/features/matches/data/match_repository.dart';
import 'package:beyond_11/features/matches/domain/cricket_match.dart';
import 'package:beyond_11/features/matches/presentation/providers/match_providers.dart';
import 'package:beyond_11/features/notifications/data/notification_repository.dart';
import 'package:beyond_11/features/notifications/domain/app_notification.dart';
import 'package:beyond_11/features/notifications/presentation/providers/notification_providers.dart';
import 'package:beyond_11/features/players/data/player_repository.dart';
import 'package:beyond_11/features/players/domain/player_profile.dart';
import 'package:beyond_11/features/players/domain/profile_edit_request.dart';
import 'package:beyond_11/features/players/presentation/providers/player_providers.dart';
import 'package:beyond_11/features/scoring/domain/delivery_event.dart';
import 'package:beyond_11/features/statistics/data/statistics_repository.dart';
import 'package:beyond_11/features/statistics/presentation/providers/statistics_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockAuthRepo extends Mock implements AuthRepository {}

class _MockPlayerRepo extends Mock implements PlayerRepository {}

class _MockAnnRepo extends Mock implements AnnouncementRepository {}

class _MockMatchRepo extends Mock implements MatchRepository {}

class _MockStatsRepo extends Mock implements StatisticsRepository {}

class _MockNotifRepo extends Mock implements NotificationRepository {}

void main() {
  late _MockAuthRepo authRepo;
  late _MockPlayerRepo playerRepo;
  late _MockAnnRepo annRepo;
  late _MockMatchRepo matchRepo;
  late _MockStatsRepo statsRepo;
  late _MockNotifRepo notifRepo;

  setUp(() {
    authRepo = _MockAuthRepo();
    playerRepo = _MockPlayerRepo();
    annRepo = _MockAnnRepo();
    matchRepo = _MockMatchRepo();
    statsRepo = _MockStatsRepo();
    notifRepo = _MockNotifRepo();

    when(() => playerRepo.watchPlayers())
        .thenAnswer((_) => Stream.value(const <PlayerProfile>[]));
    when(() => playerRepo.watchAllEditRequests())
        .thenAnswer((_) => Stream.value(const <ProfileEditRequest>[]));
    when(() => annRepo.watchAnnouncements())
        .thenAnswer((_) => Stream.value(const <Announcement>[]));
    when(() => matchRepo.watchMatches())
        .thenAnswer((_) => Stream.value(const <CricketMatch>[]));
    when(() => statsRepo.watchAllDeliveriesByMatch())
        .thenAnswer((_) => Stream.value(const <String, List<DeliveryEvent>>{}));
    when(() => notifRepo.watchUserNotifications(any()))
        .thenAnswer((_) => Stream.value(const <AppNotification>[]));
  });

  testWidgets('LoginScreen renders cleanly on 360x800 dark theme without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    when(() => authRepo.authStateChanges())
        .thenAnswer((_) => Stream<AppUser?>.value(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          supabaseReadyProvider.overrideWithValue(true),
          authRepositoryProvider.overrideWithValue(authRepo),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: ThemeMode.dark,
          home: const LoginScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('BEYOND 11'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AdminShellScreen renders cleanly on 360x800 without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    const admin = AppUser(
      uid: 'ak',
      email: 'ak@beyond11.com',
      displayName: 'AK',
      role: UserRole.superAdmin,
      jerseyNumber: 33,
    );
    when(() => authRepo.authStateChanges())
        .thenAnswer((_) => Stream.value(admin));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          supabaseReadyProvider.overrideWithValue(false),
          authRepositoryProvider.overrideWithValue(authRepo),
          playerRepositoryProvider.overrideWithValue(playerRepo),
          announcementRepositoryProvider.overrideWithValue(annRepo),
          matchRepositoryProvider.overrideWithValue(matchRepo),
          notificationRepositoryProvider.overrideWithValue(notifRepo),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const AdminShellScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('SUPER ADMIN DASHBOARD'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('PlayerShellScreen renders 5 navigation tabs cleanly on 360x800',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    const player = AppUser(
      uid: 'p1',
      email: 'p1@beyond11.com',
      displayName: 'Rohit',
      role: UserRole.player,
      jerseyNumber: 10,
    );
    when(() => authRepo.authStateChanges())
        .thenAnswer((_) => Stream.value(player));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          supabaseReadyProvider.overrideWithValue(false),
          authRepositoryProvider.overrideWithValue(authRepo),
          playerRepositoryProvider.overrideWithValue(playerRepo),
          announcementRepositoryProvider.overrideWithValue(annRepo),
          matchRepositoryProvider.overrideWithValue(matchRepo),
          statisticsRepositoryProvider.overrideWithValue(statsRepo),
          notificationRepositoryProvider.overrideWithValue(notifRepo),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const PlayerShellScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Players'), findsOneWidget);
    expect(find.text('Matches'), findsOneWidget);
    expect(find.text('Statistics'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
