import 'dart:typed_data';

import '../domain/audit_log_entry.dart';
import '../domain/player_profile.dart';
import '../domain/profile_edit_request.dart';

class PlayerFailure implements Exception {
  const PlayerFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

abstract interface class PlayerRepository {
  Stream<List<PlayerProfile>> watchPlayers();
  Stream<PlayerProfile?> watchPlayer(String playerId);
  Stream<PrivatePlayerContact> watchPrivateContact(String playerId);
  Stream<List<ProfileEditRequest>> watchPlayerEditRequests(String playerId);
  Stream<List<ProfileEditRequest>> watchAllEditRequests();
  Stream<List<AuditLogEntry>> watchAuditLogs();

  Future<void> submitProfileEditRequest({
    required PlayerProfile currentProfile,
    required PrivatePlayerContact currentContact,
    required Map<String, dynamic> proposedChanges,
    Uint8List? stagedPhotoBytes,
    String? stagedPhotoExtension,
  });

  Future<String> createPlayerAccount({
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
  });

  Future<void> setPlayerAccess({
    required String uid,
    required bool isActive,
  });

  Future<void> reviewProfileEditRequest({
    required String requestId,
    required EditRequestStatus decision,
    String? rejectionReason,
  });

  Future<void> updatePlayerDirect({
    required String playerId,
    required Map<String, dynamic> publicFields,
    Map<String, dynamic>? privateContactFields,
    Uint8List? photoBytes,
  });

  Future<void> deletePlayer(String playerId);
}

class UnconfiguredPlayerRepository implements PlayerRepository {
  @override
  Stream<List<PlayerProfile>> watchPlayers() => Stream.value(const []);

  @override
  Stream<PlayerProfile?> watchPlayer(String playerId) => Stream.value(null);

  @override
  Stream<PrivatePlayerContact> watchPrivateContact(String playerId) =>
      Stream.value(const PrivatePlayerContact());

  @override
  Stream<List<ProfileEditRequest>> watchPlayerEditRequests(String playerId) =>
      Stream.value(const []);

  @override
  Stream<List<ProfileEditRequest>> watchAllEditRequests() =>
      Stream.value(const []);

  @override
  Stream<List<AuditLogEntry>> watchAuditLogs() => Stream.value(const []);

  @override
  Future<void> submitProfileEditRequest({
    required PlayerProfile currentProfile,
    required PrivatePlayerContact currentContact,
    required Map<String, dynamic> proposedChanges,
    Uint8List? stagedPhotoBytes,
    String? stagedPhotoExtension,
  }) async {
    throw const PlayerFailure('Supabase is not configured.');
  }

  @override
  Future<String> createPlayerAccount({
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
    throw const PlayerFailure('Supabase is not configured.');
  }

  @override
  Future<void> setPlayerAccess({
    required String uid,
    required bool isActive,
  }) async {
    throw const PlayerFailure('Supabase is not configured.');
  }

  @override
  Future<void> reviewProfileEditRequest({
    required String requestId,
    required EditRequestStatus decision,
    String? rejectionReason,
  }) async {
    throw const PlayerFailure('Supabase is not configured.');
  }

  @override
  Future<void> updatePlayerDirect({
    required String playerId,
    required Map<String, dynamic> publicFields,
    Map<String, dynamic>? privateContactFields,
    Uint8List? photoBytes,
  }) async {
    throw const PlayerFailure('Supabase is not configured.');
  }

  @override
  Future<void> deletePlayer(String playerId) async {
    throw const PlayerFailure('Supabase is not configured.');
  }
}
