import 'package:beyond_11/core/theme/app_theme.dart';
import 'package:beyond_11/features/admin/presentation/screens/profile_approval_requests_screen.dart';
import 'package:beyond_11/features/auth/data/auth_repository.dart';
import 'package:beyond_11/features/auth/domain/app_user.dart';
import 'package:beyond_11/features/auth/domain/user_role.dart';
import 'package:beyond_11/features/auth/presentation/providers/auth_providers.dart';
import 'package:beyond_11/features/players/data/player_repository.dart';
import 'package:beyond_11/features/players/domain/audit_log_entry.dart';
import 'package:beyond_11/features/players/domain/player_profile.dart';
import 'package:beyond_11/features/players/domain/profile_edit_request.dart';
import 'package:beyond_11/features/players/presentation/providers/player_providers.dart';
import 'package:beyond_11/features/players/presentation/screens/edit_profile_request_screen.dart';
import 'package:beyond_11/features/players/presentation/screens/player_detail_screen.dart';
import 'package:beyond_11/features/players/presentation/screens/players_directory_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class MockPlayerRepository extends Mock implements PlayerRepository {}

class MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  late MockPlayerRepository mockPlayerRepo;
  late MockAuthRepository mockAuthRepo;

  setUpAll(() {
    registerFallbackValue(EditRequestStatus.approved);
  });

  setUp(() {
    mockPlayerRepo = MockPlayerRepository();
    mockAuthRepo = MockAuthRepository();
    when(() => mockPlayerRepo.watchAuditLogs())
        .thenAnswer((_) => Stream.value(const <AuditLogEntry>[]));
  });

  testWidgets('PlayersDirectoryScreen displays squad members', (tester) async {
    when(() => mockPlayerRepo.watchPlayers()).thenAnswer(
      (_) => Stream.value(const [
        PlayerProfile(
          id: 'ak',
          fullName: 'AK',
          jerseyName: 'AK',
          jerseyNumber: 33,
          primaryRole: 'All-Rounder',
          battingStyle: 'Right Handed',
          bowlingStyle: 'Right-arm Medium',
          battingPosition: 'No. 4',
        ),
      ]),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          playerRepositoryProvider.overrideWithValue(mockPlayerRepo),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: PlayersDirectoryScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('AK'), findsWidgets);
    expect(find.text('#33'), findsOneWidget);
  });

  testWidgets(
      'PlayerDetailScreen hides private contact from other players',
      (tester) async {
    const viewingPlayer = AppUser(
      uid: 'p2',
      email: 'p2@beyond11.com',
      displayName: 'Vikram',
      role: UserRole.player,
      jerseyNumber: 7,
    );

    when(() => mockAuthRepo.authStateChanges())
        .thenAnswer((_) => Stream.value(viewingPlayer));
    when(() => mockPlayerRepo.watchPlayer('p1')).thenAnswer(
      (_) => Stream.value(const PlayerProfile(
        id: 'p1',
        fullName: 'AK',
        jerseyName: 'AK',
        jerseyNumber: 33,
        primaryRole: 'All-Rounder',
        battingStyle: 'Right Handed',
        bowlingStyle: 'Right-arm Medium',
        battingPosition: 'No. 4',
      )),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(mockAuthRepo),
          playerRepositoryProvider.overrideWithValue(mockPlayerRepo),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const PlayerDetailScreen(playerId: 'p1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Private Contact Information'), findsNothing);
    expect(find.text('Request Profile Edit'), findsNothing);
  });

  testWidgets(
      'PlayerDetailScreen grants edit access when player.userId matches auth uid',
      (tester) async {
    const viewingPlayer = AppUser(
      uid: 'auth-uid-7',
      email: 'vikram@beyond11.com',
      displayName: 'Vikram',
      role: UserRole.player,
      jerseyNumber: 7,
    );

    when(() => mockAuthRepo.authStateChanges())
        .thenAnswer((_) => Stream.value(viewingPlayer));
    when(() => mockPlayerRepo.watchPlayer('player-uuid-7')).thenAnswer(
      (_) => Stream.value(const PlayerProfile(
        id: 'player-uuid-7',
        userId: 'auth-uid-7',
        fullName: 'Vikram',
        jerseyName: 'VIK',
        jerseyNumber: 7,
        primaryRole: 'Bowler',
        battingStyle: 'Right Handed',
        bowlingStyle: 'Right-arm Fast',
        battingPosition: 'No. 8',
      )),
    );
    when(() => mockPlayerRepo.watchPrivateContact('player-uuid-7')).thenAnswer(
      (_) => Stream.value(const PrivatePlayerContact(email: 'vikram@beyond11.com')),
    );
    when(() => mockPlayerRepo.watchPlayerEditRequests('player-uuid-7'))
        .thenAnswer((_) => Stream.value(const <ProfileEditRequest>[]));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(mockAuthRepo),
          playerRepositoryProvider.overrideWithValue(mockPlayerRepo),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const PlayerDetailScreen(playerId: 'player-uuid-7'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Request Profile Edit'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Private Contact Information'),
      300,
    );
    expect(find.text('Private Contact Information'), findsOneWidget);
  });

  testWidgets(
      'ProfileApprovalRequestsScreen shows Old vs New and approves request',
      (tester) async {
    when(() => mockPlayerRepo.watchAllEditRequests()).thenAnswer(
      (_) => Stream.value([
        ProfileEditRequest(
          id: 'req-1',
          playerId: 'p2',
          playerName: 'Vikram',
          previousValues: const {'battingPosition': 'No. 8'},
          changes: const {'battingPosition': 'No. 6'},
          status: EditRequestStatus.pending,
          submittedAt: DateTime(2026, 12, 29),
        ),
      ]),
    );
    when(
      () => mockPlayerRepo.reviewProfileEditRequest(
        requestId: 'req-1',
        decision: EditRequestStatus.approved,
        rejectionReason: null,
      ),
    ).thenAnswer((_) async {});

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          playerRepositoryProvider.overrideWithValue(mockPlayerRepo),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const ProfileApprovalRequestsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Vikram'), findsOneWidget);
    expect(find.text('Old: No. 8'), findsOneWidget);
    expect(find.text('New: No. 6'), findsOneWidget);

    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();

    verify(
      () => mockPlayerRepo.reviewProfileEditRequest(
        requestId: 'req-1',
        decision: EditRequestStatus.approved,
        rejectionReason: null,
      ),
    ).called(1);
  });

  testWidgets(
      'EditProfileRequestScreen uses structured dropdowns and shows Review Proposed Changes dialog',
      (tester) async {
    const player = PlayerProfile(
      id: 'p2',
      userId: 'u2',
      fullName: 'Vikram',
      jerseyName: 'VIK',
      jerseyNumber: 7,
      primaryRole: 'Batter',
      battingStyle: 'Right Handed',
      bowlingStyle: 'Right-arm Medium',
      battingPosition: 'No. 4',
    );
    const contact = PrivatePlayerContact(phone: '+91 90000 00000');

    when(
      () => mockPlayerRepo.submitProfileEditRequest(
        currentProfile: player,
        currentContact: contact,
        proposedChanges: any(named: 'proposedChanges'),
        stagedPhotoBytes: any(named: 'stagedPhotoBytes'),
        stagedPhotoExtension: any(named: 'stagedPhotoExtension'),
      ),
    ).thenAnswer((_) async {});

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          playerRepositoryProvider.overrideWithValue(mockPlayerRepo),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const EditProfileRequestScreen(
            player: player,
            contact: contact,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Structured dropdowns should be present (4 DropdownButtonFormFields).
    expect(find.byType(DropdownButtonFormField<String>), findsNWidgets(4));

    // Change Primary Role via dropdown from Batter -> All-Rounder.
    await tester.tap(find.text('Batter').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('All-Rounder').last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Submit Changes for Approval'));
    await tester.tap(find.text('Submit Changes for Approval'));
    await tester.pumpAndSettle();

    expect(find.text('Review Proposed Changes'), findsOneWidget);
    expect(find.text('• Primary Role: All-Rounder'), findsOneWidget);

    await tester.tap(find.text('Submit Request'));
    await tester.pumpAndSettle();

    verify(
      () => mockPlayerRepo.submitProfileEditRequest(
        currentProfile: player,
        currentContact: contact,
        proposedChanges: any(named: 'proposedChanges'),
        stagedPhotoBytes: null,
        stagedPhotoExtension: null,
      ),
    ).called(1);
  });

  testWidgets(
      'PlayerDetailScreen does not repeatedly reload when scrolling down and back up',
      (tester) async {
    const owner = AppUser(
      uid: 'u2',
      email: 'vikram@beyond11.com',
      displayName: 'Vikram',
      role: UserRole.player,
      jerseyNumber: 7,
    );
    const player = PlayerProfile(
      id: 'p2',
      userId: 'u2',
      fullName: 'Vikram',
      jerseyName: 'VIK',
      jerseyNumber: 7,
      primaryRole: 'Wicketkeeper-Batter',
      battingStyle: 'Right Handed',
      bowlingStyle: 'Does Not Bowl',
      battingPosition: 'No. 4',
      dateOfBirth: '1999-05-10',
      inspiration: 'MS Dhoni',
    );

    when(() => mockAuthRepo.authStateChanges())
        .thenAnswer((_) => Stream.value(owner));
    when(() => mockPlayerRepo.watchPlayers())
        .thenAnswer((_) => Stream.value(const [player]));
    when(() => mockPlayerRepo.watchPrivateContact('p2')).thenAnswer(
      (_) => Stream.value(
        const PrivatePlayerContact(
          email: 'vikram@beyond11.com',
          phone: '+91 90000 00000',
        ),
      ),
    );
    when(() => mockPlayerRepo.watchPlayerEditRequests('p2')).thenAnswer(
      (_) => Stream.value([
        ProfileEditRequest(
          id: 'req-1',
          playerId: 'p2',
          playerName: 'Vikram',
          previousValues: const {'primaryRole': 'Batter'},
          changes: const {'primaryRole': 'Wicketkeeper-Batter'},
          status: EditRequestStatus.approved,
          submittedAt: DateTime(2026, 12, 29),
        ),
      ]),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(mockAuthRepo),
          playerRepositoryProvider.overrideWithValue(mockPlayerRepo),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const PlayerDetailScreen(playerId: 'p2'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Scroll to bottom, back up, and back down again.
    await tester.scrollUntilVisible(
      find.text('My Profile Edit Requests'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, 800));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('My Profile Edit Requests'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(find.text('My Profile Edit Requests'), findsOneWidget);
    verify(() => mockPlayerRepo.watchPrivateContact('p2')).called(1);
    verify(() => mockPlayerRepo.watchPlayerEditRequests('p2')).called(1);
  });

  testWidgets(
      'PlayerDetailScreen confirms before deactivating player as Super Admin',
      (tester) async {
    const admin = AppUser(
      uid: 'u_ak',
      email: 'ak@beyond11.com',
      displayName: 'AK',
      role: UserRole.superAdmin,
      jerseyNumber: 33,
    );
    const player = PlayerProfile(
      id: 'p2',
      userId: 'u2',
      fullName: 'Vikram',
      jerseyName: 'VIK',
      jerseyNumber: 7,
      primaryRole: 'Batter',
      battingStyle: 'Right Handed',
      bowlingStyle: 'Does Not Bowl',
      battingPosition: 'No. 4',
      isActive: true,
    );

    when(() => mockAuthRepo.authStateChanges())
        .thenAnswer((_) => Stream.value(admin));
    when(() => mockPlayerRepo.watchPlayers())
        .thenAnswer((_) => Stream.value(const [player]));
    when(() => mockPlayerRepo.watchPrivateContact('p2'))
        .thenAnswer((_) => Stream.value(const PrivatePlayerContact()));
    when(() => mockPlayerRepo.setPlayerAccess(uid: 'p2', isActive: false))
        .thenAnswer((_) async {});

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(mockAuthRepo),
          playerRepositoryProvider.overrideWithValue(mockPlayerRepo),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const PlayerDetailScreen(playerId: 'p2'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(find.text('Deactivate Player?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    verifyNever(() => mockPlayerRepo.setPlayerAccess(uid: 'p2', isActive: false));

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deactivate'));
    await tester.pumpAndSettle();
    verify(() => mockPlayerRepo.setPlayerAccess(uid: 'p2', isActive: false))
        .called(1);
  });

  testWidgets(
      'PlayerDetailScreen shows Delete Player only to Super Admin and handles confirmation/rejection',
      (tester) async {
    const admin = AppUser(
      uid: 'u_ak',
      email: 'ak@beyond11.com',
      displayName: 'AK',
      role: UserRole.superAdmin,
      jerseyNumber: 33,
    );
    const player = PlayerProfile(
      id: 'p2',
      userId: 'u2',
      fullName: 'Vikram',
      jerseyName: 'VIK',
      jerseyNumber: 7,
      primaryRole: 'Batter',
      battingStyle: 'Right Handed',
      bowlingStyle: 'Does Not Bowl',
      battingPosition: 'No. 4',
    );

    when(() => mockAuthRepo.authStateChanges())
        .thenAnswer((_) => Stream.value(admin));
    when(() => mockPlayerRepo.watchPlayers())
        .thenAnswer((_) => Stream.value(const [player]));
    when(() => mockPlayerRepo.watchPrivateContact('p2'))
        .thenAnswer((_) => Stream.value(const PrivatePlayerContact()));
    when(() => mockPlayerRepo.deletePlayer('p2')).thenAnswer((_) async {});

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(mockAuthRepo),
          playerRepositoryProvider.overrideWithValue(mockPlayerRepo),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const PlayerDetailScreen(playerId: 'p2'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Delete Player'), findsOneWidget);
    await tester.tap(find.text('Delete Player'));
    await tester.pumpAndSettle();

    expect(find.text('Delete Vikram?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    verifyNever(() => mockPlayerRepo.deletePlayer('p2'));

    await tester.tap(find.text('Delete Player'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete Player'));
    await tester.pumpAndSettle();

    verify(() => mockPlayerRepo.deletePlayer('p2')).called(1);
  });

  testWidgets('Normal player does not see Delete Player button', (tester) async {
    const normalPlayer = AppUser(
      uid: 'u_other',
      email: 'other@beyond11.com',
      displayName: 'Other',
      role: UserRole.player,
      jerseyNumber: 12,
    );
    const player = PlayerProfile(
      id: 'p2',
      userId: 'u2',
      fullName: 'Vikram',
      jerseyName: 'VIK',
      jerseyNumber: 7,
      primaryRole: 'Batter',
      battingStyle: 'Right Handed',
      bowlingStyle: 'Does Not Bowl',
      battingPosition: 'No. 4',
    );

    when(() => mockAuthRepo.authStateChanges())
        .thenAnswer((_) => Stream.value(normalPlayer));
    when(() => mockPlayerRepo.watchPlayers())
        .thenAnswer((_) => Stream.value(const [player]));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(mockAuthRepo),
          playerRepositoryProvider.overrideWithValue(mockPlayerRepo),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const PlayerDetailScreen(playerId: 'p2'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Delete Player'), findsNothing);
  });

  group('PlayerDetailScreen email fallback and privacy', () {
    testWidgets(
        'uses contact.email first, then authorizedEmail, then owner currentUser.email, else Pending',
        (tester) async {
      const ownerUser = AppUser(
        uid: 'auth-uid-7',
        email: 'session@beyond11.com',
        displayName: 'Vikram',
        role: UserRole.player,
        jerseyNumber: 7,
      );

      Future<void> pumpProfile({
        required PlayerProfile player,
        required PrivatePlayerContact contact,
        AppUser user = ownerUser,
      }) async {
        when(() => mockAuthRepo.authStateChanges())
            .thenAnswer((_) => Stream.value(user));
        when(() => mockPlayerRepo.watchPlayer('player-uuid-7'))
            .thenAnswer((_) => Stream.value(player));
        when(() => mockPlayerRepo.watchPrivateContact('player-uuid-7'))
            .thenAnswer((_) => Stream.value(contact));
        when(() => mockPlayerRepo.watchPlayerEditRequests('player-uuid-7'))
            .thenAnswer((_) => Stream.value(const <ProfileEditRequest>[]));

        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              authRepositoryProvider.overrideWithValue(mockAuthRepo),
              playerRepositoryProvider.overrideWithValue(mockPlayerRepo),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const PlayerDetailScreen(playerId: 'player-uuid-7'),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Private Contact Information'),
          300,
        );
      }

      const basePlayer = PlayerProfile(
        id: 'player-uuid-7',
        userId: 'auth-uid-7',
        authorizedEmail: 'authorized@beyond11.com',
        fullName: 'Vikram',
        jerseyName: 'VIK',
        jerseyNumber: 7,
        primaryRole: 'Bowler',
        battingStyle: 'Right Handed',
        bowlingStyle: 'Right-arm Fast',
        battingPosition: 'No. 8',
      );

      // 1. contact.email takes priority over authorizedEmail and currentUser.email
      await pumpProfile(
        player: basePlayer,
        contact: const PrivatePlayerContact(email: '  contact@beyond11.com  '),
      );
      expect(find.text('contact@beyond11.com'), findsOneWidget);
      expect(find.text('authorized@beyond11.com'), findsNothing);

      // 2. Falls back to authorizedEmail when contact.email is null/whitespace
      await pumpProfile(
        player: basePlayer,
        contact: const PrivatePlayerContact(email: '   '),
      );
      expect(find.text('authorized@beyond11.com'), findsOneWidget);

      // 3. Falls back to currentUser.email for owner when both are null/empty
      await pumpProfile(
        player: const PlayerProfile(
          id: 'player-uuid-7',
          userId: 'auth-uid-7',
          authorizedEmail: '  ',
          fullName: 'Vikram',
          jerseyName: 'VIK',
          jerseyNumber: 7,
          primaryRole: 'Bowler',
          battingStyle: 'Right Handed',
          bowlingStyle: 'Right-arm Fast',
          battingPosition: 'No. 8',
        ),
        contact: const PrivatePlayerContact(),
      );
      expect(find.text('session@beyond11.com'), findsOneWidget);

      // 4. Displays Pending when all email sources are empty
      await pumpProfile(
        player: const PlayerProfile(
          id: 'player-uuid-7',
          userId: 'auth-uid-7',
          fullName: 'Vikram',
          jerseyName: 'VIK',
          jerseyNumber: 7,
          primaryRole: 'Bowler',
          battingStyle: 'Right Handed',
          bowlingStyle: 'Right-arm Fast',
          battingPosition: 'No. 8',
        ),
        contact: const PrivatePlayerContact(),
        user: const AppUser(
          uid: 'auth-uid-7',
          email: '  ',
          displayName: 'Vikram',
          role: UserRole.player,
          jerseyNumber: 7,
        ),
      );
      expect(find.text('Private Contact Information'), findsOneWidget);
      // Both Email and Phone are 'Pending' here.
      expect(find.text('Pending'), findsNWidgets(2));
    });

    testWidgets(
        'admin viewing another player sees authorizedEmail fallback but never admin email',
        (tester) async {
      const adminUser = AppUser(
        uid: 'admin-uid',
        email: 'ak-admin@beyond11.com',
        displayName: 'AK',
        role: UserRole.superAdmin,
        jerseyNumber: 33,
      );

      when(() => mockAuthRepo.authStateChanges())
          .thenAnswer((_) => Stream.value(adminUser));
      when(() => mockPlayerRepo.watchPlayer('player-uuid-7')).thenAnswer(
        (_) => Stream.value(const PlayerProfile(
          id: 'player-uuid-7',
          userId: 'other-user-uid',
          authorizedEmail: 'vikram@beyond11.com',
          fullName: 'Vikram',
          jerseyName: 'VIK',
          jerseyNumber: 7,
          primaryRole: 'Bowler',
          battingStyle: 'Right Handed',
          bowlingStyle: 'Right-arm Fast',
          battingPosition: 'No. 8',
        )),
      );
      when(() => mockPlayerRepo.watchPrivateContact('player-uuid-7'))
          .thenAnswer((_) => Stream.value(const PrivatePlayerContact()));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(mockAuthRepo),
            playerRepositoryProvider.overrideWithValue(mockPlayerRepo),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const PlayerDetailScreen(playerId: 'player-uuid-7'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Private Contact Information'),
        300,
      );

      expect(find.text('vikram@beyond11.com'), findsOneWidget);
      expect(find.text('ak-admin@beyond11.com'), findsNothing);

      // When target player also has no authorizedEmail, admin sees Pending, not admin email.
      when(() => mockPlayerRepo.watchPlayer('player-uuid-8')).thenAnswer(
        (_) => Stream.value(const PlayerProfile(
          id: 'player-uuid-8',
          userId: 'other-user-uid-8',
          fullName: 'Rohan',
          jerseyName: 'ROH',
          jerseyNumber: 8,
          primaryRole: 'Batter',
          battingStyle: 'Right Handed',
          bowlingStyle: 'Does Not Bowl',
          battingPosition: 'No. 3',
        )),
      );
      when(() => mockPlayerRepo.watchPrivateContact('player-uuid-8'))
          .thenAnswer((_) => Stream.value(const PrivatePlayerContact()));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(mockAuthRepo),
            playerRepositoryProvider.overrideWithValue(mockPlayerRepo),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const PlayerDetailScreen(playerId: 'player-uuid-8'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Private Contact Information'),
        300,
      );

      expect(find.text('ak-admin@beyond11.com'), findsNothing);
      expect(find.text('Pending'), findsNWidgets(2));
    });

    testWidgets(
        'other players never see private contact section or authorizedEmail',
        (tester) async {
      const otherPlayer = AppUser(
        uid: 'other-uid',
        email: 'other@beyond11.com',
        displayName: 'Other',
        role: UserRole.player,
        jerseyNumber: 12,
      );

      when(() => mockAuthRepo.authStateChanges())
          .thenAnswer((_) => Stream.value(otherPlayer));
      when(() => mockPlayerRepo.watchPlayer('player-uuid-7')).thenAnswer(
        (_) => Stream.value(const PlayerProfile(
          id: 'player-uuid-7',
          userId: 'auth-uid-7',
          authorizedEmail: 'vikram@beyond11.com',
          fullName: 'Vikram',
          jerseyName: 'VIK',
          jerseyNumber: 7,
          primaryRole: 'Bowler',
          battingStyle: 'Right Handed',
          bowlingStyle: 'Right-arm Fast',
          battingPosition: 'No. 8',
        )),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(mockAuthRepo),
            playerRepositoryProvider.overrideWithValue(mockPlayerRepo),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const PlayerDetailScreen(playerId: 'player-uuid-7'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Private Contact Information'), findsNothing);
      expect(find.text('vikram@beyond11.com'), findsNothing);
    });
  });
}
