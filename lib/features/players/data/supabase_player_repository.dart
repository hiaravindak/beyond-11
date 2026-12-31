import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/notifications/push_notification_service.dart';
import '../../../core/storage/storage_url_service.dart';
import '../domain/audit_log_entry.dart';
import '../domain/player_profile.dart';
import '../domain/profile_edit_request.dart';
import 'player_repository.dart';

class SupabasePlayerRepository implements PlayerRepository {
  SupabasePlayerRepository({
    required this.client,
    required this.storage,
  });

  final SupabaseClient client;
  final StorageUrlService storage;

  @override
  Stream<List<PlayerProfile>> watchPlayers() {
    return client
        .from('players')
        .stream(primaryKey: ['id'])
        .order('jersey_number', ascending: true)
        .map((rows) => rows.map(PlayerProfile.fromSupabase).toList());
  }

  @override
  Stream<PlayerProfile?> watchPlayer(String playerId) {
    return client
        .from('players')
        .stream(primaryKey: ['id'])
        .eq('id', playerId)
        .map(
          (rows) =>
              rows.isEmpty ? null : PlayerProfile.fromSupabase(rows.first),
        );
  }

  @override
  Stream<PrivatePlayerContact> watchPrivateContact(String playerId) {
    return client
        .from('player_private_contacts')
        .stream(primaryKey: ['player_id'])
        .eq('player_id', playerId)
        .map(
          (rows) => rows.isEmpty
              ? const PrivatePlayerContact()
              : PrivatePlayerContact.fromSupabase(rows.first),
        );
  }

  @override
  Stream<List<ProfileEditRequest>> watchPlayerEditRequests(String playerId) {
    return client
        .from('profile_edit_requests')
        .stream(primaryKey: ['id'])
        .eq('player_id', playerId)
        .order('submitted_at', ascending: false)
        .map((rows) => rows.map(ProfileEditRequest.fromSupabase).toList());
  }

  @override
  Stream<List<ProfileEditRequest>> watchAllEditRequests() {
    return client
        .from('profile_edit_requests')
        .stream(primaryKey: ['id'])
        .order('submitted_at', ascending: false)
        .map((rows) => rows.map(ProfileEditRequest.fromSupabase).toList());
  }

  @override
  Stream<List<AuditLogEntry>> watchAuditLogs() {
    return client
        .from('audit_logs')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .limit(100)
        .map((rows) => rows.map(AuditLogEntry.fromSupabase).toList());
  }

  @override
  Future<void> submitProfileEditRequest({
    required PlayerProfile currentProfile,
    required PrivatePlayerContact currentContact,
    required Map<String, dynamic> proposedChanges,
    Uint8List? stagedPhotoBytes,
    String? stagedPhotoExtension,
  }) async {
    final authUid = client.auth.currentUser?.id;
    if (authUid == null) {
      throw const PlayerFailure('You must be signed in to submit changes.');
    }

    final original = <String, dynamic>{
      'fullName': currentProfile.fullName,
      'jerseyName': currentProfile.jerseyName,
      'jerseyNumber': currentProfile.jerseyNumber,
      'primaryRole': currentProfile.primaryRole,
      'battingStyle': currentProfile.battingStyle,
      'bowlingStyle': currentProfile.bowlingStyle,
      'battingPosition': currentProfile.battingPosition,
      'dateOfBirth': currentProfile.dateOfBirth,
      'inspiration': currentProfile.inspiration,
      'photoUrl': currentProfile.photoUrl,
      'phone': currentContact.phone,
      'emergencyContact': currentContact.emergencyContact,
    };

    final changes = Map<String, dynamic>.from(proposedChanges);
    final proposedRole = changes['primaryRole'] as String?;
    if (proposedRole != null &&
        !PlayerProfileOptions.primaryRoles.contains(proposedRole.trim())) {
      throw const PlayerFailure('Invalid Primary Role selected.');
    }
    if (stagedPhotoBytes != null) {
      final pendingRows = await client
          .from('profile_edit_requests')
          .select('id, changes')
          .eq('player_id', currentProfile.id)
          .eq('status', 'pending');
      final hasPendingPhoto = pendingRows.any((row) {
        final c = row['changes'] as Map?;
        return c != null && c.containsKey('photoUrl');
      });
      if (hasPendingPhoto) {
        throw const PlayerFailure(
          'You already have a pending photo request awaiting Super Admin review.',
        );
      }

      final ext = (stagedPhotoExtension ?? 'jpg').replaceAll('.', '');
      final stagedRef = await storage.uploadProfileRequestPhoto(
        authUid: authUid,
        fileName: '${currentProfile.id}.$ext',
        bytes: stagedPhotoBytes,
        contentType: ext == 'png' ? 'image/png' : 'image/jpeg',
      );
      changes['photoUrl'] = stagedRef;
    }

    final diff = computeProfileDiff(original: original, proposed: changes);
    if (diff.changes.isEmpty) {
      throw const PlayerFailure('No changes detected to submit.');
    }

    // Server trigger populate_profile_edit_request_snapshot() populates
    // authoritative player_name, player_photo_url, and previous_values.
    await client.from('profile_edit_requests').insert({
      'player_id': currentProfile.id,
      'requested_by_user_id': authUid,
      'player_name': currentProfile.fullName,
      'player_photo_url': currentProfile.photoUrl,
      'previous_values': diff.previousValues,
      'changes': diff.changes,
      'status': 'pending',
    });
  }

  /// Normalizes an optional email address, converting `null`, empty, or
  /// whitespace-only values to `null`, and trimming/lowercasing valid ones.
  static String? normalizeOptionalEmail(String? raw) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    return trimmed.toLowerCase();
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
    final normalizedEmail = normalizeOptionalEmail(email);
    if (!PlayerProfileOptions.primaryRoles.contains(primaryRole.trim())) {
      throw const PlayerFailure('Invalid Primary Role selected.');
    }
    try {
      final inserted = await client
          .from('players')
          .insert({
            'authorized_email': normalizedEmail,
            'full_name': fullName.trim(),
            'jersey_name': jerseyName.trim(),
            'jersey_number': jerseyNumber,
            'primary_role': primaryRole,
            'batting_style': battingStyle,
            'bowling_style': bowlingStyle,
            'batting_position': battingPosition,
            'date_of_birth': dateOfBirth,
            'inspiration': inspiration,
            'is_active': true,
          })
          .select('id')
          .single();

      final playerId = inserted['id'] as String;

      if ((phone != null && phone.trim().isNotEmpty) ||
          normalizedEmail != null) {
        await client.from('player_private_contacts').upsert({
          'player_id': playerId,
          'email': ?normalizedEmail,
          if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
        });
      }

      return playerId;
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        final msg = e.message.toLowerCase();
        if (msg.contains('authorized_email') || msg.contains('email')) {
          throw const PlayerFailure(
            'This email is already authorized for another player.',
          );
        }
        if (msg.contains('jersey_number')) {
          throw const PlayerFailure(
            'This jersey number is already assigned to another player.',
          );
        }
      }
      throw PlayerFailure(e.message);
    }
  }

  @override
  Future<void> setPlayerAccess({
    required String uid,
    required bool isActive,
  }) async {
    try {
      // `uid` passed from PlayerDetailScreen is `player.id` (UUID).
      await client
          .from('players')
          .update({'is_active': isActive}).eq('id', uid);
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        final msg = e.message.toLowerCase();
        if (msg.contains('authorized_email') || msg.contains('email')) {
          throw const PlayerFailure(
            'This email is already authorized for another player.',
          );
        }
        if (msg.contains('jersey_number')) {
          throw const PlayerFailure(
            'This jersey number is already assigned to another player.',
          );
        }
      }
      throw PlayerFailure(e.message);
    }
  }

  @override
  Future<void> reviewProfileEditRequest({
    required String requestId,
    required EditRequestStatus decision,
    String? rejectionReason,
  }) async {
    try {
      final reqRow = await client
          .from('profile_edit_requests')
          .select(
            'player_id, requested_by_user_id, status, changes, previous_values',
          )
          .eq('id', requestId)
          .maybeSingle();

      if (reqRow == null) {
        throw const PlayerFailure('Profile edit request not found.');
      }
      if ((reqRow['status'] as String?) != 'pending') {
        throw const PlayerFailure(
          'This profile edit request has already been reviewed.',
        );
      }

      final changes =
          Map<String, dynamic>.from(reqRow['changes'] as Map? ?? const {});
      final previousValues = Map<String, dynamic>.from(
        reqRow['previous_values'] as Map? ?? const {},
      );
      final stagedPhotoRef = changes['photoUrl'] as String?;
      final previousPhotoRef = previousValues['photoUrl'] as String?;
      final playerId = reqRow['player_id'] as String?;

      // 1. Promote staged photo BEFORE marking the request approved so a
      //    storage failure never leaves the request approved with a broken/private URL.
      String? promotedRef;
      if (decision == EditRequestStatus.approved &&
          stagedPhotoRef != null &&
          playerId != null &&
          stagedPhotoRef
              .startsWith('${StorageUrlService.bucketProfileRequests}:')) {
        promotedRef = await storage.promoteProfilePhotoToAvatar(
          sourceRef: stagedPhotoRef,
          playerId: playerId,
        );
      }

      // 2. Atomically record approval/rejection, audit log, and notification.
      await client.rpc(
        'review_profile_edit_request',
        params: {
          'p_request_id': requestId,
          'p_decision': decision.name,
          'p_rejection_reason': rejectionReason,
        },
      );

      // 3. Point canonical player & user records at the promoted public-team avatar.
      if (decision == EditRequestStatus.approved &&
          promotedRef != null &&
          playerId != null) {
        await client
            .from('players')
            .update({'photo_url': promotedRef}).eq('id', playerId);

        final playerRow = await client
            .from('players')
            .select('user_id')
            .eq('id', playerId)
            .maybeSingle();
        final linkedUserId = playerRow?['user_id'] as String?;
        if (linkedUserId != null) {
          await client
              .from('users')
              .update({'photo_url': promotedRef}).eq('id', linkedUserId);
        }

        storage.invalidate(previousPhotoRef);
        storage.invalidate(promotedRef);

        // Clean up staged photo and superseded avatar only after canonical update succeeds.
        if (stagedPhotoRef != null) {
          await storage.deleteRef(stagedPhotoRef);
        }
        if (previousPhotoRef != null &&
            previousPhotoRef != promotedRef &&
            previousPhotoRef
                .startsWith('${StorageUrlService.bucketPlayerAvatars}:')) {
          await storage.deleteRef(previousPhotoRef);
        }
      }

      final requesterUid = reqRow['requested_by_user_id'] as String?;
      if (requesterUid != null && requesterUid.isNotEmpty) {
        await invokePushNotificationSafely(
          client,
          contextLabel: 'profile_review($requestId)',
          body: {
            'recipient_user_ids': [requesterUid],
            'type': 'profile_review',
            'title': decision == EditRequestStatus.approved
                ? 'Profile Update Approved'
                : 'Profile Update Rejected',
            'body': decision == EditRequestStatus.approved
                ? 'Your BEYOND 11 profile changes have been approved.'
                : (rejectionReason?.trim().isNotEmpty == true
                    ? 'Your profile update was rejected: $rejectionReason'
                    : 'Your profile update request was rejected by Super Admin AK.'),
            'reference_id': requestId,
            'idempotency_key': 'profile_review:$requestId:${decision.name}',
          },
        );
      }
    } on StoragePromotionException catch (e) {
      throw PlayerFailure(e.message);
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        final msg = e.message.toLowerCase();
        if (msg.contains('authorized_email') || msg.contains('email')) {
          throw const PlayerFailure(
            'This email is already authorized for another player.',
          );
        }
        if (msg.contains('jersey_number')) {
          throw const PlayerFailure(
            'This jersey number is already assigned to another player.',
          );
        }
      }
      throw PlayerFailure(e.message);
    }
  }

  @override
  Future<void> updatePlayerDirect({
    required String playerId,
    required Map<String, dynamic> publicFields,
    Map<String, dynamic>? privateContactFields,
    Uint8List? photoBytes,
  }) async {
    try {
      final updateData = <String, dynamic>{};
      const keyMap = <String, String>{
        'fullName': 'full_name',
        'jerseyName': 'jersey_name',
        'jerseyNumber': 'jersey_number',
        'primaryRole': 'primary_role',
        'battingStyle': 'batting_style',
        'bowlingStyle': 'bowling_style',
        'battingPosition': 'batting_position',
        'dateOfBirth': 'date_of_birth',
        'inspiration': 'inspiration',
        'photoUrl': 'photo_url',
        'isActive': 'is_active',
        'authorizedEmail': 'authorized_email',
      };
      const allowedColumns = <String>{
        'full_name',
        'jersey_name',
        'jersey_number',
        'primary_role',
        'batting_style',
        'bowling_style',
        'batting_position',
        'date_of_birth',
        'inspiration',
        'photo_url',
        'is_active',
        'authorized_email',
      };

      for (final entry in publicFields.entries) {
        final col = keyMap[entry.key] ?? entry.key;
        if (!allowedColumns.contains(col)) continue;
        if (col == 'primary_role') {
          final roleVal = (entry.value as String?)?.trim() ?? '';
          if (!PlayerProfileOptions.primaryRoles.contains(roleVal)) {
            throw const PlayerFailure('Invalid Primary Role selected.');
          }
          updateData[col] = roleVal;
        } else if (col == 'authorized_email') {
          updateData[col] = normalizeOptionalEmail(entry.value as String?);
        } else {
          updateData[col] = entry.value;
        }
      }

      if (photoBytes != null) {
        final avatarRef = await storage.uploadBytes(
          bucket: StorageUrlService.bucketPlayerAvatars,
          path: '$playerId/avatar_${DateTime.now().millisecondsSinceEpoch}.jpg',
          bytes: photoBytes,
          contentType: 'image/jpeg',
        );
        updateData['photo_url'] = avatarRef;
      }

      if (updateData.isNotEmpty) {
        await client.from('players').update(updateData).eq('id', playerId);
      }

      if (privateContactFields != null && privateContactFields.isNotEmpty) {
        await client.from('player_private_contacts').upsert({
          'player_id': playerId,
          if (privateContactFields.containsKey('email'))
            'email': privateContactFields['email'],
          if (privateContactFields.containsKey('phone'))
            'phone': privateContactFields['phone'],
          if (privateContactFields.containsKey('emergencyContact'))
            'emergency_contact': privateContactFields['emergencyContact'],
        });
      }
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        final msg = e.message.toLowerCase();
        if (msg.contains('authorized_email') || msg.contains('email')) {
          throw const PlayerFailure(
            'This email is already authorized for another player.',
          );
        }
        if (msg.contains('jersey_number')) {
          throw const PlayerFailure(
            'This jersey number is already assigned to another player.',
          );
        }
      }
      throw PlayerFailure(e.message);
    }
  }

  @override
  Future<void> deletePlayer(String playerId) async {
    try {
      await client.rpc(
        'delete_player_safely',
        params: {'p_player_id': playerId},
      );
    } on PostgrestException catch (e) {
      throw PlayerFailure(
        e.message.isNotEmpty
            ? e.message
            : 'Unable to delete player. Please try again.',
      );
    }
  }
}
