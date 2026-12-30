import 'package:beyond_11/core/mock/mock_club_store.dart';
import 'package:beyond_11/core/theme/app_theme.dart';
import 'package:beyond_11/features/auth/domain/user_role.dart';
import 'package:beyond_11/features/auth/presentation/providers/auth_providers.dart';
import 'package:beyond_11/features/auth/presentation/screens/login_screen.dart';
import 'package:beyond_11/features/players/data/player_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('MockClubStore 14-player roster & auth', () {
    late MockClubStore store;

    setUp(() {
      store = MockClubStore();
    });

    test('prepopulates all 14 BEYOND 11 players with AK #33 as Super Admin', () async {
      final players = await store.watchPlayers().first;
      expect(players.length, 14);

      final ak = players.firstWhere((p) => p.jerseyNumber == 33);
      expect(ak.jerseyName, 'AK');
      expect(ak.fullName, 'Aravindkumar Sakthivel');
      expect(ak.isSuperAdmin, isTrue);

      final hari = players.firstWhere((p) => p.jerseyNumber == 1);
      expect(hari.jerseyName, 'HARI');
      expect(hari.formattedJerseyNumber, '01');
      expect(hari.hasFullName, isFalse);

      final sreeHari = players.firstWhere((p) => p.jerseyNumber == 27);
      expect(sreeHari.jerseyName, 'SREE HARI');
      final sreeContact = await store.watchPrivateContact(sreeHari.id).first;
      expect(sreeContact.phone, isNull);
    });

    test('verifies default password convention and password change', () async {
      final akUser = await store.signInWithPlayer(
        playerId: 'p_ak_33',
        password: 'AK33',
      );
      expect(akUser.role, UserRole.superAdmin);
      expect(akUser.mustChangePassword, isTrue);

      await store.signOut();

      final hariUser = await store.signInWithPlayer(
        playerId: 'p_hari_01',
        password: 'HARI01',
      );
      expect(hariUser.role, UserRole.player);

      await store.changePassword(
        playerId: 'p_hari_01',
        currentPassword: 'HARI01',
        newPassword: 'new_secure_password',
      );

      expect(
        () => store.signInWithPlayer(playerId: 'p_hari_01', password: 'HARI01'),
        throwsStateError,
      );

      final updatedUser = await store.signInWithPlayer(
        playerId: 'p_hari_01',
        password: 'new_secure_password',
      );
      expect(updatedUser.mustChangePassword, isFalse);
    });

    test('rejects duplicate jersey numbers and duplicate mobile numbers', () async {
      expect(
        () => store.createPlayerAccount(
          email: '',
          fullName: 'Test Player',
          jerseyName: 'TEST',
          jerseyNumber: 33,
          primaryRole: 'Batter',
          battingStyle: 'Right Handed',
          bowlingStyle: 'None',
          battingPosition: 'Middle Order',
        ),
        throwsA(isA<PlayerFailure>()),
      );

      expect(
        () => store.createPlayerAccount(
          email: '',
          fullName: 'Test Player',
          jerseyName: 'TEST',
          jerseyNumber: 99,
          primaryRole: 'Batter',
          battingStyle: 'Right Handed',
          bowlingStyle: 'None',
          battingPosition: 'Middle Order',
          phone: '7825096728',
        ),
        throwsA(isA<PlayerFailure>()),
      );
    });
  });

  testWidgets('Mock mode LoginScreen shows searchable player selector without mobile numbers',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          supabaseReadyProvider.overrideWithValue(false),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const LoginScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('SELECT YOUR IDENTITY'), findsOneWidget);
    expect(find.text('Aravindkumar Sakthivel'), findsOneWidget);
    // Mobile numbers must never appear in the public selector.
    expect(find.textContaining('7825096728'), findsNothing);
  });
}
