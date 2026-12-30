import 'dart:async';

import 'package:beyond_11/core/mock/mock_club_store.dart';
import 'package:beyond_11/core/storage/storage_url_service.dart';
import 'package:beyond_11/features/matches/domain/cricket_match.dart';
import 'package:beyond_11/features/players/data/player_repository.dart';
import 'package:beyond_11/features/players/data/supabase_player_repository.dart';
import 'package:beyond_11/features/players/domain/player_profile.dart';
import 'package:beyond_11/features/players/domain/profile_edit_request.dart';
import 'package:beyond_11/features/players/presentation/providers/player_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MockPlayerRepository extends Mock implements PlayerRepository {}

class _MockSupabaseClient extends Mock implements SupabaseClient {}

class _MockSupabaseQueryBuilder extends Mock implements SupabaseQueryBuilder {}

class _MockStorageUrlService extends Mock implements StorageUrlService {}

class _FakeFilterBuilder extends Fake
    implements PostgrestFilterBuilder<dynamic> {
  _FakeFilterBuilder(this.onEq);
  final void Function(String column, Object value) onEq;

  @override
  PostgrestFilterBuilder<dynamic> eq(String column, Object value) {
    onEq(column, value);
    return this;
  }

  @override
  Future<R> then<R>(
    FutureOr<R> Function(dynamic value) onValue, {
    Function? onError,
  }) {
    return Future<dynamic>.value(null).then(onValue, onError: onError);
  }
}

void main() {
  group('computeProfileDiff', () {
    test('captures only modified fields and ignores unchanged ones', () {
      final diff = computeProfileDiff(
        original: {
          'fullName': 'AK',
          'jerseyNumber': 33,
          'battingPosition': 'No. 4',
        },
        proposed: {
          'fullName': 'AK',
          'jerseyNumber': 33,
          'battingPosition': 'No. 3',
        },
      );

      expect(diff.previousValues, {'battingPosition': 'No. 4'});
      expect(diff.changes, {'battingPosition': 'No. 3'});
    });

    test('returns empty diff when nothing changed', () {
      final diff = computeProfileDiff(
        original: {'fullName': 'Rohit', 'jerseyNumber': 10},
        proposed: {'fullName': 'Rohit', 'jerseyNumber': 10},
      );

      expect(diff.previousValues, isEmpty);
      expect(diff.changes, isEmpty);
    });
  });

  group('EditRequestStatus', () {
    test('parses valid statuses and defaults unknown to pending', () {
      expect(EditRequestStatus.fromString('approved'), EditRequestStatus.approved);
      expect(EditRequestStatus.fromString('rejected'), EditRequestStatus.rejected);
      expect(EditRequestStatus.fromString('pending'), EditRequestStatus.pending);
      expect(EditRequestStatus.fromString('other'), EditRequestStatus.pending);
      expect(EditRequestStatus.fromString(null), EditRequestStatus.pending);
    });
  });

  group('PlayerProfile defaults', () {
    test('initializes career stats to zero without dummy values', () {
      const profile = PlayerProfile(
        id: 'p1',
        fullName: 'AK',
        jerseyName: 'AK',
        jerseyNumber: 33,
        primaryRole: 'All-Rounder',
        battingStyle: 'Right Handed',
        bowlingStyle: 'Right-arm Medium',
        battingPosition: 'No. 4',
      );

      expect(profile.totalMatches, 0);
      expect(profile.totalRuns, 0);
      expect(profile.totalWickets, 0);
      expect(profile.bestBowling, '-');
    });

    test('isOwnedBy compares userId rather than player.id', () {
      const linked = PlayerProfile(
        id: 'player-uuid-1',
        userId: 'auth-uid-1',
        authorizedEmail: 'ak@beyond11.com',
        fullName: 'AK',
        jerseyName: 'AK',
        jerseyNumber: 33,
        primaryRole: 'All-Rounder',
        battingStyle: 'Right Handed',
        bowlingStyle: 'Right-arm Medium',
        battingPosition: 'No. 4',
      );
      const unlinked = PlayerProfile(
        id: 'auth-uid-1',
        userId: null,
        fullName: 'Unlinked',
        jerseyName: 'UNL',
        jerseyNumber: 99,
        primaryRole: 'Batter',
        battingStyle: 'Right Handed',
        bowlingStyle: 'None',
        battingPosition: 'Opener',
      );

      expect(linked.isOwnedBy('auth-uid-1'), isTrue);
      expect(linked.isOwnedBy('player-uuid-1'), isFalse);
      expect(unlinked.isOwnedBy('auth-uid-1'), isFalse);
    });
  });

  group('filteredPlayersProvider', () {
    test('filters by search query and role', () async {
      final mockRepo = MockPlayerRepository();
      const players = [
        PlayerProfile(
          id: '1',
          fullName: 'AK',
          jerseyName: 'AK',
          jerseyNumber: 33,
          primaryRole: 'All-Rounder',
          battingStyle: 'Right Handed',
          bowlingStyle: 'Right-arm Medium',
          battingPosition: 'No. 4',
        ),
        PlayerProfile(
          id: '2',
          fullName: 'Vikram',
          jerseyName: 'VIK',
          jerseyNumber: 7,
          primaryRole: 'Bowler',
          battingStyle: 'Left Handed',
          bowlingStyle: 'Left-arm Fast',
          battingPosition: 'No. 9',
        ),
      ];

      when(() => mockRepo.watchPlayers())
          .thenAnswer((_) => Stream.value(players));

      final container = ProviderContainer(
        overrides: [playerRepositoryProvider.overrideWithValue(mockRepo)],
      );
      addTearDown(container.dispose);

      // Keep provider alive while awaiting initial stream emission.
      container.listen(playersListProvider, (_, _) {});
      await container.read(playersListProvider.future);

      expect(container.read(filteredPlayersProvider).value?.length, 2);

      container.read(playerRoleFilterProvider.notifier).setRole('Bowler');
      expect(
        container.read(filteredPlayersProvider).value?.map((p) => p.id),
        ['2'],
      );

      container.read(playerRoleFilterProvider.notifier).setRole('All');
      container.read(playerSearchQueryProvider.notifier).setQuery('33');
      expect(
        container.read(filteredPlayersProvider).value?.map((p) => p.id),
        ['1'],
      );
    });
  });

  group('SupabasePlayerRepository.normalizeOptionalEmail', () {
    test('returns null for null, empty, and whitespace-only values', () {
      expect(SupabasePlayerRepository.normalizeOptionalEmail(null), isNull);
      expect(SupabasePlayerRepository.normalizeOptionalEmail(''), isNull);
      expect(SupabasePlayerRepository.normalizeOptionalEmail('   \t\n '), isNull);
    });

    test('trims and lowercases valid non-empty email addresses', () {
      expect(
        SupabasePlayerRepository.normalizeOptionalEmail(
          '  Beyond11.Player@Gmail.COM  ',
        ),
        'beyond11.player@gmail.com',
      );
    });
  });

  group('Priority 0: Primary Role update & schema safety', () {
    test('updatePlayerDirect strips is_super_admin and updates primary_role cleanly', () async {
      final client = _MockSupabaseClient();
      final playersTable = _MockSupabaseQueryBuilder();
      final storage = _MockStorageUrlService();

      Map<String, dynamic>? capturedUpdate;
      String? capturedEqId;

      when(() => client.from('players')).thenAnswer((_) => playersTable);
      when(() => playersTable.update(any())).thenAnswer((inv) {
        capturedUpdate =
            Map<String, dynamic>.from(inv.positionalArguments.first as Map);
        return _FakeFilterBuilder((col, val) {
          if (col == 'id') capturedEqId = val as String;
        });
      });

      final repo = SupabasePlayerRepository(client: client, storage: storage);
      await repo.updatePlayerDirect(
        playerId: 'p-1',
        publicFields: {
          'primary_role': 'Wicketkeeper-Batter',
          'is_super_admin': true,
          'authorized_email': '  Player@Beyond11.COM  ',
        },
      );

      expect(capturedEqId, 'p-1');
      expect(capturedUpdate, isNotNull);
      expect(capturedUpdate!.containsKey('is_super_admin'), isFalse);
      expect(capturedUpdate!['primary_role'], 'Wicketkeeper-Batter');
      expect(capturedUpdate!['authorized_email'], 'player@beyond11.com');
    });

    test('updatePlayerDirect and createPlayerAccount reject invalid primary_role', () async {
      final client = _MockSupabaseClient();
      final storage = _MockStorageUrlService();
      final repo = SupabasePlayerRepository(client: client, storage: storage);

      await expectLater(
        () => repo.updatePlayerDirect(
          playerId: 'p-1',
          publicFields: {'primary_role': 'InvalidRole'},
        ),
        throwsA(isA<PlayerFailure>()),
      );

      await expectLater(
        () => repo.createPlayerAccount(
          email: '',
          fullName: 'Test Player',
          jerseyName: 'TEST',
          jerseyNumber: 99,
          primaryRole: 'InvalidRole',
          battingStyle: 'Right Handed',
          bowlingStyle: 'Right-arm Medium',
          battingPosition: 'No. 4',
        ),
        throwsA(isA<PlayerFailure>()),
      );
    });

    test('normalizes Wicket Keeper Batter variants and syncs playerDetailProvider with playersListProvider', () async {
      expect(
        PlayerProfileOptions.normalizePrimaryRole('Wicket Keeper Batter'),
        'Wicketkeeper-Batter',
      );
      expect(
        PlayerProfileOptions.matchesRoleFilter(
          'Wicket Keeper Batter',
          'Wicketkeeper-Batter',
        ),
        isTrue,
      );

      final mockRepo = MockPlayerRepository();
      final ctrl = StreamController<List<PlayerProfile>>.broadcast();
      addTearDown(ctrl.close);

      when(() => mockRepo.watchPlayers()).thenAnswer((_) => ctrl.stream);

      final container = ProviderContainer(
        overrides: [playerRepositoryProvider.overrideWithValue(mockRepo)],
      );
      addTearDown(container.dispose);

      container.listen(playersListProvider, (_, _) {});

      ctrl.add(const [
        PlayerProfile(
          id: 'p1',
          fullName: 'Hari',
          jerseyName: 'HARI',
          jerseyNumber: 1,
          primaryRole: 'Batter',
          battingStyle: 'Right Handed',
          bowlingStyle: 'Does Not Bowl',
          battingPosition: 'Opener',
        ),
      ]);
      await container.read(playersListProvider.future);
      container.listen(playerDetailProvider('p1'), (_, _) {});
      expect(container.read(playerDetailProvider('p1')).value?.primaryRole, 'Batter');

      // Simulate Realtime update from Supabase across devices
      ctrl.add(const [
        PlayerProfile(
          id: 'p1',
          fullName: 'Hari',
          jerseyName: 'HARI',
          jerseyNumber: 1,
          primaryRole: 'Wicketkeeper-Batter',
          battingStyle: 'Right Handed',
          bowlingStyle: 'Does Not Bowl',
          battingPosition: 'Opener',
        ),
      ]);
      await Future<void>.delayed(Duration.zero);

      expect(
        container.read(playerDetailProvider('p1')).value?.primaryRole,
        'Wicketkeeper-Batter',
      );
      verifyNever(() => mockRepo.watchPlayer('p1'));
    });
  });

  group('Safe Delete Player (MockClubStore & SupabasePlayerRepository)', () {
    test('deletes player without historical match records and cleans private/request data', () async {
      final store = MockClubStore(seedSampleData: false);
      await store.signInWithPlayer(playerId: 'p_ak_33', password: 'AK33');
      final newId = await store.createPlayerAccount(
        email: 'temp@beyond11.com',
        fullName: 'Temp Player',
        jerseyName: 'TEMP',
        jerseyNumber: 99,
        primaryRole: 'Batter',
        battingStyle: 'Right Handed',
        bowlingStyle: 'Does Not Bowl',
        battingPosition: 'No. 4',
        phone: '+91 90000 00001',
      );

      final before = await store.watchPlayers().first;
      expect(before.any((p) => p.id == newId), isTrue);

      await store.deletePlayer(newId);

      final after = await store.watchPlayers().first;
      expect(after.any((p) => p.id == newId), isFalse);
      final contact = await store.watchPrivateContact(newId).first;
      expect(contact.email, isNull);
    });

    test('blocks deleting player with historical match records and preserves match/scorecard', () async {
      final store = MockClubStore(seedSampleData: false);
      await store.signInWithPlayer(playerId: 'p_ak_33', password: 'AK33');
      final matchId = await store.createMatch(
        title: 'Club Friendly',
        opponent: 'Strikers',
        venue: 'Turf',
        matchDate: DateTime(2026, 12, 31, 7, 0),
        format: MatchFormat.values.first,
        overs: 20,
        createdBy: 'u_ak_33',
        playingXiIds: const ['p_kanth_07'],
      );

      await expectLater(
        () => store.deletePlayer('p_kanth_07'),
        throwsA(
          isA<PlayerFailure>().having(
            (e) => e.message,
            'message',
            contains('historical match records'),
          ),
        ),
      );

      final matches = await store.watchMatches().first;
      expect(matches.any((m) => m.id == matchId && m.playingXiIds.contains('p_kanth_07')), isTrue);
    });

    test('blocks non-admin from deleting players', () async {
      final store = MockClubStore(seedSampleData: false);
      await store.signInWithPlayer(playerId: 'p_kanth_07', password: 'KANTH07');

      await expectLater(
        () => store.deletePlayer('p_hari_01'),
        throwsA(isA<PlayerFailure>()),
      );
    });

    test('SupabasePlayerRepository.deletePlayer calls delete_player_safely RPC', () async {
      final client = _MockSupabaseClient();
      final storage = _MockStorageUrlService();
      when(
        () => client.rpc('delete_player_safely', params: {'p_player_id': 'p-temp'}),
      ).thenAnswer((_) => _FakeFilterBuilder((_, _) {}));

      final repo = SupabasePlayerRepository(client: client, storage: storage);
      await repo.deletePlayer('p-temp');

      verify(
        () => client.rpc('delete_player_safely', params: {'p_player_id': 'p-temp'}),
      ).called(1);
    });
  });
}
