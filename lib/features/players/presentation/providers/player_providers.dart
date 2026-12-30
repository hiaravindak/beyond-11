import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/mock/mock_repositories.dart';
import '../../../../core/storage/storage_url_service.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/player_repository.dart';
import '../../data/supabase_player_repository.dart';
import '../../domain/audit_log_entry.dart';
import '../../domain/player_profile.dart';
import '../../domain/profile_edit_request.dart';

final playerRepositoryProvider = Provider<PlayerRepository>((ref) {
  final isReady = ref.watch(supabaseReadyProvider);
  if (!isReady) {
    return MockPlayerRepository(ref.watch(mockClubStoreProvider));
  }
  return SupabasePlayerRepository(
    client: ref.watch(supabaseClientProvider),
    storage: ref.watch(storageUrlServiceProvider),
  );
});

final playersListProvider = StreamProvider<List<PlayerProfile>>((ref) {
  return ref.watch(playerRepositoryProvider).watchPlayers();
});

final _playerByIdStreamProvider =
    StreamProvider.family<PlayerProfile?, String>((ref, playerId) {
  return ref.watch(playerRepositoryProvider).watchPlayer(playerId);
});

final playerDetailProvider =
    Provider.family<AsyncValue<PlayerProfile?>, String>((ref, playerId) {
  final listAsync = ref.watch(playersListProvider);
  final fromList = listAsync.value?.where((p) => p.id == playerId).firstOrNull;
  if (fromList != null) {
    return AsyncValue.data(fromList);
  }
  return ref.watch(_playerByIdStreamProvider(playerId));
});

/// Resolves the authenticated user's linked [PlayerProfile] by `userId == uid`.
final currentPlayerProfileProvider = Provider<AsyncValue<PlayerProfile?>>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return const AsyncValue.data(null);
  return ref.watch(playersListProvider).whenData((players) {
    return players.where((p) => p.userId == user.uid).firstOrNull;
  });
});

final privateContactProvider =
    StreamProvider.family<PrivatePlayerContact, String>((ref, playerId) {
  return ref.watch(playerRepositoryProvider).watchPrivateContact(playerId);
});

final myEditRequestsProvider =
    StreamProvider.family<List<ProfileEditRequest>, String>((ref, playerId) {
  return ref.watch(playerRepositoryProvider).watchPlayerEditRequests(playerId);
});

final allEditRequestsProvider = StreamProvider<List<ProfileEditRequest>>((ref) {
  return ref.watch(playerRepositoryProvider).watchAllEditRequests();
});

final pendingRequestsCountProvider = Provider<int>((ref) {
  final requests = ref.watch(allEditRequestsProvider).value ?? const [];
  return requests.where((r) => r.status == EditRequestStatus.pending).length;
});

final auditLogsProvider = StreamProvider<List<AuditLogEntry>>((ref) {
  return ref.watch(playerRepositoryProvider).watchAuditLogs();
});

class PlayerSearchNotifier extends Notifier<String> {
  @override
  String build() => '';

  void setQuery(String query) => state = query;
}

final playerSearchQueryProvider =
    NotifierProvider<PlayerSearchNotifier, String>(PlayerSearchNotifier.new);

class PlayerRoleFilterNotifier extends Notifier<String> {
  @override
  String build() => 'All';

  void setRole(String role) => state = role;
}

final playerRoleFilterProvider =
    NotifierProvider<PlayerRoleFilterNotifier, String>(
  PlayerRoleFilterNotifier.new,
);

final filteredPlayersProvider = Provider<AsyncValue<List<PlayerProfile>>>((ref) {
  final playersAsync = ref.watch(playersListProvider);
  final query = ref.watch(playerSearchQueryProvider).trim().toLowerCase();
  final roleFilter = ref.watch(playerRoleFilterProvider);

  return playersAsync.whenData((players) {
    return players.where((p) {
      final matchesRole =
          PlayerProfileOptions.matchesRoleFilter(p.primaryRole, roleFilter);
      final matchesQuery = query.isEmpty ||
          p.fullName.toLowerCase().contains(query) ||
          p.jerseyName.toLowerCase().contains(query) ||
          p.jerseyNumber.toString().contains(query) ||
          p.formattedJerseyNumber.contains(query);
      return matchesRole && matchesQuery;
    }).toList();
  });
});

class PlayerActionController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<bool> submitEditRequest({
    required PlayerProfile currentProfile,
    required PrivatePlayerContact currentContact,
    required Map<String, dynamic> proposedChanges,
    Uint8List? stagedPhotoBytes,
    String? stagedPhotoExtension,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(playerRepositoryProvider).submitProfileEditRequest(
            currentProfile: currentProfile,
            currentContact: currentContact,
            proposedChanges: proposedChanges,
            stagedPhotoBytes: stagedPhotoBytes,
            stagedPhotoExtension: stagedPhotoExtension,
          );
    });
    return !state.hasError;
  }

  Future<bool> createPlayer({
    required String email,
    String password = '',
    required String fullName,
    required String jerseyName,
    required int jerseyNumber,
    required String primaryRole,
    required String battingStyle,
    required String bowlingStyle,
    required String battingPosition,
    String? dateOfBirth,
    String? inspiration,
    String? phone,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(playerRepositoryProvider).createPlayerAccount(
            email: email,
            password: password,
            fullName: fullName,
            jerseyName: jerseyName,
            jerseyNumber: jerseyNumber,
            primaryRole: primaryRole,
            battingStyle: battingStyle,
            bowlingStyle: bowlingStyle,
            battingPosition: battingPosition,
            dateOfBirth: dateOfBirth,
            inspiration: inspiration,
            phone: phone,
          );
      ref.invalidate(playersListProvider);
    });
    return !state.hasError;
  }

  Future<bool> setPlayerAccess({
    required String uid,
    required bool isActive,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref
          .read(playerRepositoryProvider)
          .setPlayerAccess(uid: uid, isActive: isActive);
      ref.invalidate(playersListProvider);
    });
    return !state.hasError;
  }

  Future<bool> reviewEditRequest({
    required String requestId,
    required EditRequestStatus decision,
    String? rejectionReason,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(playerRepositoryProvider).reviewProfileEditRequest(
            requestId: requestId,
            decision: decision,
            rejectionReason: rejectionReason,
          );
      ref.invalidate(playersListProvider);
      ref.invalidate(allEditRequestsProvider);
      ref.invalidate(auditLogsProvider);
    });
    return !state.hasError;
  }

  Future<bool> updatePlayerDirect({
    required String playerId,
    required Map<String, dynamic> publicFields,
    Map<String, dynamic>? privateContactFields,
    Uint8List? photoBytes,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(playerRepositoryProvider).updatePlayerDirect(
            playerId: playerId,
            publicFields: publicFields,
            privateContactFields: privateContactFields,
            photoBytes: photoBytes,
          );
      ref.invalidate(playersListProvider);
      ref.invalidate(privateContactProvider(playerId));
    });
    return !state.hasError;
  }

  Future<bool> deletePlayer(String playerId) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(playerRepositoryProvider).deletePlayer(playerId);
      ref.invalidate(playersListProvider);
      ref.invalidate(allEditRequestsProvider);
      ref.invalidate(privateContactProvider(playerId));
    });
    return !state.hasError;
  }
}

final playerActionControllerProvider =
    AsyncNotifierProvider<PlayerActionController, void>(
  PlayerActionController.new,
);
