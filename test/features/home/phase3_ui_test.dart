import 'package:beyond_11/core/theme/app_theme.dart';
import 'package:beyond_11/features/announcements/data/announcement_repository.dart';
import 'package:beyond_11/features/announcements/domain/announcement.dart';
import 'package:beyond_11/features/announcements/presentation/providers/announcement_providers.dart';
import 'package:beyond_11/features/announcements/presentation/screens/announcements_screen.dart';
import 'package:beyond_11/features/auth/data/auth_repository.dart';
import 'package:beyond_11/features/auth/domain/app_user.dart';
import 'package:beyond_11/features/auth/domain/user_role.dart';
import 'package:beyond_11/features/auth/presentation/providers/auth_providers.dart';
import 'package:beyond_11/features/home/presentation/screens/player_home_tab.dart';
import 'package:beyond_11/features/matches/data/match_repository.dart';
import 'package:beyond_11/features/matches/domain/cricket_match.dart';
import 'package:beyond_11/features/matches/presentation/providers/match_providers.dart';
import 'package:beyond_11/features/matches/presentation/screens/matches_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class MockAnnouncementRepo extends Mock implements AnnouncementRepository {}

class MockMatchRepo extends Mock implements MatchRepository {}

class MockAuthRepo extends Mock implements AuthRepository {}

void main() {
  late MockAnnouncementRepo mockAnnRepo;
  late MockMatchRepo mockMatchRepo;
  late MockAuthRepo mockAuthRepo;

  final sampleAnnouncement = Announcement(
    id: 'a1',
    title: 'Sunday Match Day Reporting',
    description: 'Report at 6:30 AM in full BEYOND 11 kit.',
    category: AnnouncementCategory.matchDay,
    announcementDate: DateTime(2027, 1, 3, 6, 30),
    publishedBy: 'ak',
  );

  final sampleMatch = CricketMatch(
    id: 'm1',
    title: 'Premier Cup',
    opponent: 'Titans XI',
    venue: 'Central Ground',
    matchDate: DateTime.now().add(const Duration(days: 2)),
    format: MatchFormat.overs20,
    overs: 20,
    status: MatchStatus.upcoming,
  );

  setUp(() {
    mockAnnRepo = MockAnnouncementRepo();
    mockMatchRepo = MockMatchRepo();
    mockAuthRepo = MockAuthRepo();

    when(() => mockAnnRepo.watchAnnouncements())
        .thenAnswer((_) => Stream.value([sampleAnnouncement]));
    when(() => mockMatchRepo.watchMatches())
        .thenAnswer((_) => Stream.value([sampleMatch]));
  });

  testWidgets('AnnouncementsScreen hides Post FAB for players', (tester) async {
    const player = AppUser(
      uid: 'p1',
      email: 'p1@beyond11.com',
      displayName: 'Rohit',
      role: UserRole.player,
      jerseyNumber: 10,
    );
    when(() => mockAuthRepo.authStateChanges())
        .thenAnswer((_) => Stream.value(player));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(mockAuthRepo),
          announcementRepositoryProvider.overrideWithValue(mockAnnRepo),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const AnnouncementsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sunday Match Day Reporting'), findsOneWidget);
    expect(find.text('Post'), findsNothing);
  });

  testWidgets('AnnouncementsScreen shows Post FAB for Super Admin AK',
      (tester) async {
    const admin = AppUser(
      uid: 'ak',
      email: 'ak@beyond11.com',
      displayName: 'AK',
      role: UserRole.superAdmin,
      jerseyNumber: 33,
    );
    when(() => mockAuthRepo.authStateChanges())
        .thenAnswer((_) => Stream.value(admin));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(mockAuthRepo),
          announcementRepositoryProvider.overrideWithValue(mockAnnRepo),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const AnnouncementsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Post'), findsOneWidget);
  });

  testWidgets('PlayerHomeTab renders match & announcement', (tester) async {
    const player = AppUser(
      uid: 'p1',
      email: 'p1@beyond11.com',
      displayName: 'Rohit',
      role: UserRole.player,
      jerseyNumber: 10,
    );
    when(() => mockAuthRepo.authStateChanges())
        .thenAnswer((_) => Stream.value(player));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(mockAuthRepo),
          announcementRepositoryProvider.overrideWithValue(mockAnnRepo),
          matchRepositoryProvider.overrideWithValue(mockMatchRepo),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: PlayerHomeTab(onNavigateTab: (_) {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('BEYOND 11 vs Titans XI'), findsOneWidget);
    expect(find.text('Sunday Match Day Reporting'), findsOneWidget);
  });

  testWidgets('MatchesScreen renders scheduled match tabs', (tester) async {
    const player = AppUser(
      uid: 'p1',
      email: 'p1@beyond11.com',
      displayName: 'Rohit',
      role: UserRole.player,
      jerseyNumber: 10,
    );
    when(() => mockAuthRepo.authStateChanges())
        .thenAnswer((_) => Stream.value(player));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(mockAuthRepo),
          matchRepositoryProvider.overrideWithValue(mockMatchRepo),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const MatchesScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Upcoming'), findsWidgets);
    expect(find.text('BEYOND 11 vs Titans XI'), findsOneWidget);
  });
}
