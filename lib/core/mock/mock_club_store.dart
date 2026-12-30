import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../../features/announcements/domain/announcement.dart';
import '../../features/auth/domain/app_user.dart';
import '../../features/auth/domain/user_role.dart';
import '../../features/gallery/domain/gallery_item.dart';
import '../../features/matches/data/match_repository.dart';
import '../../features/matches/domain/cricket_match.dart';
import '../../features/notifications/domain/app_notification.dart';
import '../../features/performance_cards/data/performance_card_repository.dart';
import '../../features/performance_cards/domain/performance_card_data.dart';
import '../../features/players/data/player_repository.dart';
import '../../features/players/domain/audit_log_entry.dart';
import '../../features/players/domain/player_profile.dart';
import '../../features/players/domain/profile_edit_request.dart';
import '../../features/scoring/data/scoring_repository.dart';
import '../../features/scoring/domain/delivery_event.dart';
import 'mock_roster_data.dart';

/// Deterministic one-way hash helper for local/mock password verification.
///
/// Production authentication must always use Supabase Auth; this ensures
/// even mock state never stores passwords in plaintext.
abstract final class MockPasswordHasher {
  static String hash(String rawPassword, {required String salt}) {
    final bytes = utf8.encode('b11::$salt::$rawPassword');
    var h1 = 0x811c9dc5;
    var h2 = 0x9e3779b9;
    for (final b in bytes) {
      h1 ^= b;
      h1 = (h1 * 0x01000193) & 0xFFFFFFFF;
      h2 = ((h2 << 5) + h2 + b) & 0xFFFFFFFF;
    }
    return '${h1.toRadixString(16).padLeft(8, '0')}${h2.toRadixString(16).padLeft(8, '0')}';
  }
}

/// Central reactive in-memory store for the frontend mock/demo mode.
///
/// Keeps mock data completely separate from production Supabase repositories.
class MockClubStore {
  MockClubStore({bool seedSampleData = false}) {
    _players = List<PlayerProfile>.from(MockRosterData.initialPlayers());
    _privateContacts = Map<String, PrivatePlayerContact>.from(
      MockRosterData.initialPrivateContacts(),
    );
    _matches = List<CricketMatch>.from(
      seedSampleData
          ? MockRosterData.sampleMatchesForTesting()
          : MockRosterData.initialMatches(),
    );
    final rawInnings = seedSampleData
        ? MockRosterData.sampleInningsConfigsForTesting()
        : MockRosterData.initialInningsConfigs();
    _inningsConfigs = {
      for (final entry in rawInnings.entries)
        entry.key: List<InningsConfig>.from(entry.value),
    };
    final rawDeliveries = seedSampleData
        ? MockRosterData.sampleDeliveriesForTesting()
        : MockRosterData.initialDeliveries();
    _deliveriesByMatch = {
      for (final entry in rawDeliveries.entries)
        entry.key: List<DeliveryEvent>.from(entry.value),
    };
    _announcements = List<Announcement>.from(
      MockRosterData.initialAnnouncements(),
    );
    _notifications = List<AppNotification>.from(
      MockRosterData.initialNotifications(),
    );
    _galleryItems = List<GalleryItem>.from(MockRosterData.initialGalleryItems());

    // Initialize hashed default passwords: Jersey name + Jersey number (leading zeros preserved).
    for (final p in _players) {
      final defaultPwd = '${p.jerseyName}${p.formattedJerseyNumber}';
      _passwordHashes[p.id] = MockPasswordHasher.hash(defaultPwd, salt: p.id);
      _firstLoginPending.add(p.id);
    }
  }

  AppUser? _currentUser;
  late List<PlayerProfile> _players;
  late Map<String, PrivatePlayerContact> _privateContacts;
  final Map<String, String> _passwordHashes = {};
  final Set<String> _firstLoginPending = {};
  final List<ProfileEditRequest> _editRequests = [];
  final List<AuditLogEntry> _auditLogs = [];
  late List<CricketMatch> _matches;
  late Map<String, List<InningsConfig>> _inningsConfigs;
  late Map<String, List<DeliveryEvent>> _deliveriesByMatch;
  late List<Announcement> _announcements;
  final Set<String> _readAnnouncementIds = {};
  late List<AppNotification> _notifications;
  late List<GalleryItem> _galleryItems;
  final Map<String, List<ArchivedPerformanceCard>> _archivedCards = {};
  final Map<String, Uint8List> _mockImages = {};

  Uint8List? getMockImage(String ref) => _mockImages[ref];

  final _authCtrl = StreamController<AppUser?>.broadcast();
  final _playersCtrl = StreamController<List<PlayerProfile>>.broadcast();
  final _contactsCtrl = StreamController<String>.broadcast();
  final _editRequestsCtrl =
      StreamController<List<ProfileEditRequest>>.broadcast();
  final _auditLogsCtrl = StreamController<List<AuditLogEntry>>.broadcast();
  final _matchesCtrl = StreamController<List<CricketMatch>>.broadcast();
  final _inningsCtrl = StreamController<String>.broadcast();
  final _deliveriesCtrl = StreamController<String>.broadcast();
  final _announcementsCtrl = StreamController<List<Announcement>>.broadcast();
  final _readAnnCtrl = StreamController<Set<String>>.broadcast();
  final _notificationsCtrl =
      StreamController<List<AppNotification>>.broadcast();
  final _galleryCtrl = StreamController<List<GalleryItem>>.broadcast();
  final _cardsCtrl = StreamController<String>.broadcast();

  // --- Auth ---
  AppUser? get currentUser => _currentUser;

  Stream<AppUser?> watchAuth() async* {
    yield _currentUser;
    yield* _authCtrl.stream;
  }

  Future<AppUser> signInWithPlayer({
    required String playerId,
    required String password,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final player = _players.where((p) => p.id == playerId).firstOrNull;
    if (player == null) {
      throw StateError('Selected player was not found.');
    }
    if (!player.isActive) {
      throw StateError(
        'Your account is currently deactivated. Contact Super Admin AK (#33).',
      );
    }
    final expectedHash = _passwordHashes[player.id];
    final providedHash = MockPasswordHasher.hash(password, salt: player.id);
    if (expectedHash == null || expectedHash != providedHash) {
      throw StateError('Invalid password. Check your jersey name and number.');
    }

    final user = AppUser(
      uid: player.userId ?? 'u_${player.id}',
      email: player.authorizedEmail ?? '',
      displayName: player.displayName,
      role: player.isSuperAdmin ? UserRole.superAdmin : UserRole.player,
      phoneNumber: _privateContacts[player.id]?.phone,
      jerseyNumber: player.jerseyNumber,
      isActive: player.isActive,
      photoUrl: player.photoUrl,
      mustChangePassword: _firstLoginPending.contains(player.id),
    );
    _currentUser = user;
    _authCtrl.add(user);
    return user;
  }

  Future<void> changePassword({
    required String playerId,
    required String currentPassword,
    required String newPassword,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final expectedHash = _passwordHashes[playerId];
    final currentHash =
        MockPasswordHasher.hash(currentPassword, salt: playerId);
    if (expectedHash != currentHash) {
      throw StateError('Current password is incorrect.');
    }
    if (newPassword.trim().length < 4) {
      throw StateError('New password must be at least 4 characters.');
    }
    _passwordHashes[playerId] =
        MockPasswordHasher.hash(newPassword, salt: playerId);
    _firstLoginPending.remove(playerId);
    if (_currentUser != null) {
      _currentUser = _currentUser!.copyWith(mustChangePassword: false);
      _authCtrl.add(_currentUser);
    }
  }

  Future<void> signOut() async {
    _currentUser = null;
    _authCtrl.add(null);
  }

  // --- Players ---
  Stream<List<PlayerProfile>> watchPlayers() async* {
    yield List.unmodifiable(_players);
    yield* _playersCtrl.stream;
  }

  Stream<PlayerProfile?> watchPlayer(String playerId) async* {
    yield _players.where((p) => p.id == playerId).firstOrNull;
    yield* _playersCtrl.stream.map(
      (list) => list.where((p) => p.id == playerId).firstOrNull,
    );
  }

  Stream<PrivatePlayerContact> watchPrivateContact(String playerId) async* {
    yield _privateContacts[playerId] ?? const PrivatePlayerContact();
    yield* _contactsCtrl.stream
        .where((id) => id == playerId)
        .map((id) => _privateContacts[id] ?? const PrivatePlayerContact());
  }

  Stream<List<ProfileEditRequest>> watchPlayerEditRequests(
    String playerId,
  ) async* {
    yield _editRequests.where((r) => r.playerId == playerId).toList();
    yield* _editRequestsCtrl.stream.map(
      (list) => list.where((r) => r.playerId == playerId).toList(),
    );
  }

  Stream<List<ProfileEditRequest>> watchAllEditRequests() async* {
    yield List.unmodifiable(_editRequests);
    yield* _editRequestsCtrl.stream;
  }

  Stream<List<AuditLogEntry>> watchAuditLogs() async* {
    yield List.unmodifiable(_auditLogs);
    yield* _auditLogsCtrl.stream;
  }

  void _validateUniqueJerseyAndPhone({
    required int jerseyNumber,
    String? phone,
    String? excludePlayerId,
  }) {
    final dupJersey = _players.any(
      (p) => p.id != excludePlayerId && p.jerseyNumber == jerseyNumber,
    );
    if (dupJersey) {
      throw PlayerFailure(
        'Jersey #${jerseyNumber.toString().padLeft(2, '0')} is already assigned to another player.',
      );
    }

    final cleanPhone = phone?.trim() ?? '';
    if (cleanPhone.isNotEmpty) {
      final dupPhone = _privateContacts.entries.any(
        (e) =>
            e.key != excludePlayerId &&
            (e.value.phone?.trim() ?? '') == cleanPhone,
      );
      if (dupPhone) {
        throw const PlayerFailure(
          'This mobile number is already registered to another player.',
        );
      }
    }
  }

  Future<String> createPlayerAccount({
    required String email,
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
    bool isSuperAdmin = false,
  }) async {
    _validateUniqueJerseyAndPhone(
      jerseyNumber: jerseyNumber,
      phone: phone,
    );

    final id = 'p_${DateTime.now().millisecondsSinceEpoch}';
    final userId = 'u_$id';
    final cleanJerseyName = jerseyName.trim().isEmpty
        ? fullName.trim().toUpperCase()
        : jerseyName.trim().toUpperCase();

    final player = PlayerProfile(
      id: id,
      userId: userId,
      authorizedEmail: email.trim().isEmpty ? null : email.trim().toLowerCase(),
      fullName: fullName.trim(),
      jerseyName: cleanJerseyName,
      jerseyNumber: jerseyNumber,
      primaryRole: primaryRole,
      battingStyle: battingStyle,
      bowlingStyle: bowlingStyle,
      battingPosition: battingPosition,
      dateOfBirth: dateOfBirth,
      inspiration: inspiration,
      isActive: true,
      isSuperAdmin: isSuperAdmin,
    );

    _players = [..._players, player];
    _privateContacts[id] = PrivatePlayerContact(
      email: email.trim().isEmpty ? null : email.trim().toLowerCase(),
      phone: phone?.trim().isEmpty ?? true ? null : phone?.trim(),
    );

    final defaultPwd = '${player.jerseyName}${player.formattedJerseyNumber}';
    _passwordHashes[id] = MockPasswordHasher.hash(defaultPwd, salt: id);
    _firstLoginPending.add(id);

    _logAudit(
      action: 'player_created',
      targetId: id,
      targetName: player.displayName,
      details: 'Registered #${player.formattedJerseyNumber} (${player.jerseyName})',
    );
    _playersCtrl.add(List.unmodifiable(_players));
    _contactsCtrl.add(id);
    return id;
  }

  Future<void> updatePlayerDirect({
    required String playerId,
    required Map<String, dynamic> publicFields,
    Map<String, dynamic>? privateContactFields,
  }) async {
    final idx = _players.indexWhere((p) => p.id == playerId);
    if (idx < 0) throw const PlayerFailure('Player not found.');
    final existing = _players[idx];

    final nextJersey =
        (publicFields['jersey_number'] as num?)?.toInt() ?? existing.jerseyNumber;
    final nextPhone = privateContactFields?['phone'] as String? ??
        _privateContacts[playerId]?.phone;

    _validateUniqueJerseyAndPhone(
      jerseyNumber: nextJersey,
      phone: nextPhone,
      excludePlayerId: playerId,
    );

    final updated = PlayerProfile(
      id: existing.id,
      userId: existing.userId,
      authorizedEmail:
          publicFields['authorized_email'] as String? ?? existing.authorizedEmail,
      fullName: publicFields['full_name'] as String? ?? existing.fullName,
      jerseyName:
          publicFields['jersey_name'] as String? ?? existing.jerseyName,
      jerseyNumber: nextJersey,
      primaryRole:
          publicFields['primary_role'] as String? ?? existing.primaryRole,
      battingStyle:
          publicFields['batting_style'] as String? ?? existing.battingStyle,
      bowlingStyle:
          publicFields['bowling_style'] as String? ?? existing.bowlingStyle,
      battingPosition:
          publicFields['batting_position'] as String? ?? existing.battingPosition,
      dateOfBirth:
          publicFields['date_of_birth'] as String? ?? existing.dateOfBirth,
      inspiration:
          publicFields['inspiration'] as String? ?? existing.inspiration,
      photoUrl: publicFields['photo_url'] as String? ?? existing.photoUrl,
      isActive: publicFields['is_active'] as bool? ?? existing.isActive,
      isSuperAdmin:
          publicFields['is_super_admin'] as bool? ?? existing.isSuperAdmin,
    );

    _players = [
      ..._players.sublist(0, idx),
      updated,
      ..._players.sublist(idx + 1),
    ];

    if (privateContactFields != null) {
      final oldContact = _privateContacts[playerId] ?? const PrivatePlayerContact();
      _privateContacts[playerId] = PrivatePlayerContact(
        email: privateContactFields.containsKey('email')
            ? privateContactFields['email'] as String?
            : oldContact.email,
        phone: privateContactFields.containsKey('phone')
            ? privateContactFields['phone'] as String?
            : oldContact.phone,
        emergencyContact: privateContactFields.containsKey('emergency_contact')
            ? privateContactFields['emergency_contact'] as String?
            : oldContact.emergencyContact,
      );
      _contactsCtrl.add(playerId);
    }

    _logAudit(
      action: 'player_updated',
      targetId: playerId,
      targetName: updated.displayName,
      details: 'Updated player record #${updated.formattedJerseyNumber}',
    );
    _playersCtrl.add(List.unmodifiable(_players));
  }

  Future<void> setPlayerAccess({
    required String uid,
    required bool isActive,
  }) async {
    final idx = _players.indexWhere((p) => p.userId == uid || p.id == uid);
    if (idx < 0) throw const PlayerFailure('Player not found.');
    final p = _players[idx];
    await updatePlayerDirect(
      playerId: p.id,
      publicFields: {'is_active': isActive},
    );
    _logAudit(
      action: isActive ? 'player_activated' : 'player_deactivated',
      targetId: p.id,
      targetName: p.displayName,
      details: isActive ? 'Activated player access' : 'Deactivated player access',
    );
  }

  Future<void> deletePlayer(String playerId) async {
    if (_currentUser?.role != UserRole.superAdmin) {
      throw const PlayerFailure('Only Super Admin AK can delete players.');
    }
    final idx = _players.indexWhere((p) => p.id == playerId);
    if (idx < 0) throw const PlayerFailure('Player record not found.');
    final p = _players[idx];
    if (p.userId != null && p.userId == _currentUser?.uid) {
      throw const PlayerFailure(
        'You cannot delete your own Super Admin player profile.',
      );
    }

    final hasMatchRef = _matches.any(
      (m) =>
          m.playerOfTheMatchId == playerId ||
          m.assignedScorerId == playerId ||
          m.backupScorerId == playerId ||
          m.playingXiIds.contains(playerId) ||
          m.substituteIds.contains(playerId) ||
          m.captainId == playerId ||
          m.wicketkeeperId == playerId,
    );
    final hasDeliveryRef = _deliveriesByMatch.values.any(
      (list) => list.any(
        (d) =>
            d.strikerId == playerId ||
            d.nonStrikerId == playerId ||
            d.bowlerId == playerId ||
            d.dismissedBatterId == playerId ||
            d.fielderId == playerId,
      ),
    );
    if (hasMatchRef ||
        hasDeliveryRef ||
        p.totalMatches > 0 ||
        p.totalRuns > 0 ||
        p.totalWickets > 0) {
      throw const PlayerFailure(
        'This player has historical match records and cannot be permanently deleted. Deactivate the player instead.',
      );
    }

    _players = _players.where((item) => item.id != playerId).toList();
    _privateContacts.remove(playerId);
    _editRequests.removeWhere((r) => r.playerId == playerId);
    _contactsCtrl.add(playerId);
    _editRequestsCtrl.add(List.unmodifiable(_editRequests));
    _logAudit(
      action: 'player_deleted',
      targetId: playerId,
      targetName: p.displayName,
      details: 'Permanently deleted player #${p.formattedJerseyNumber}',
    );
    _playersCtrl.add(List.unmodifiable(_players));
  }

  Future<void> submitProfileEditRequest({
    required PlayerProfile currentProfile,
    required PrivatePlayerContact currentContact,
    required Map<String, dynamic> proposedChanges,
    Uint8List? stagedPhotoBytes,
    String? stagedPhotoExtension,
  }) async {
    final changes = Map<String, dynamic>.from(proposedChanges);
    if (stagedPhotoBytes != null) {
      final hasPendingPhoto = _editRequests.any(
        (r) =>
            r.playerId == currentProfile.id &&
            r.status == EditRequestStatus.pending &&
            r.changes.containsKey('photoUrl'),
      );
      if (hasPendingPhoto) {
        throw const PlayerFailure(
          'You already have a pending photo request awaiting Super Admin review.',
        );
      }
      final ext = (stagedPhotoExtension ?? 'jpg').replaceAll('.', '');
      final stagedRef =
          'mock-mem://staged_${currentProfile.id}_${DateTime.now().millisecondsSinceEpoch}.$ext';
      _mockImages[stagedRef] = stagedPhotoBytes;
      changes['photoUrl'] = stagedRef;
    }

    final req = ProfileEditRequest(
      id: 'req_${DateTime.now().millisecondsSinceEpoch}',
      playerId: currentProfile.id,
      playerName: currentProfile.displayName,
      playerPhotoUrl: currentProfile.photoUrl,
      requestedByUserId: _currentUser?.uid ?? currentProfile.userId ?? '',
      status: EditRequestStatus.pending,
      changes: changes,
      previousValues: {
        'fullName': currentProfile.fullName,
        'primaryRole': currentProfile.primaryRole,
        'battingStyle': currentProfile.battingStyle,
        'bowlingStyle': currentProfile.bowlingStyle,
        'photoUrl': currentProfile.photoUrl,
        'phone': currentContact.phone,
        'emergencyContact': currentContact.emergencyContact,
        'email': currentContact.email,
      },
      submittedAt: DateTime.now(),
    );
    _editRequests.insert(0, req);
    _editRequestsCtrl.add(List.unmodifiable(_editRequests));
  }

  Future<void> reviewProfileEditRequest({
    required String requestId,
    required EditRequestStatus decision,
    String? rejectionReason,
  }) async {
    final idx = _editRequests.indexWhere((r) => r.id == requestId);
    if (idx < 0) return;
    final req = _editRequests[idx];
    if (req.status != EditRequestStatus.pending) {
      throw const PlayerFailure('This profile request has already been reviewed.');
    }

    String? promotedPhotoRef;
    final stagedPhotoRef = req.changes['photoUrl'] as String?;

    if (decision == EditRequestStatus.approved &&
        stagedPhotoRef != null &&
        stagedPhotoRef.startsWith('mock-mem://staged_')) {
      final bytes = _mockImages[stagedPhotoRef];
      if (bytes == null) {
        throw const PlayerFailure(
          'Staged photo could not be loaded for promotion. Request remains pending.',
        );
      }
      promotedPhotoRef =
          'mock-mem://avatar_${req.playerId}_${DateTime.now().millisecondsSinceEpoch}.jpg';
      _mockImages[promotedPhotoRef] = bytes;
    }

    final updated = ProfileEditRequest(
      id: req.id,
      playerId: req.playerId,
      playerName: req.playerName,
      playerPhotoUrl: req.playerPhotoUrl,
      requestedByUserId: req.requestedByUserId,
      status: decision,
      changes: {
        ...req.changes,
        'photoUrl': ?promotedPhotoRef,
      },
      previousValues: req.previousValues,
      submittedAt: req.submittedAt,
      reviewedAt: DateTime.now(),
      reviewedBy: _currentUser?.uid,
      rejectionReason: rejectionReason,
    );
    _editRequests[idx] = updated;
    _editRequestsCtrl.add(List.unmodifiable(_editRequests));

    if (decision == EditRequestStatus.approved) {
      final changes = updated.changes;
      await updatePlayerDirect(
        playerId: req.playerId,
        publicFields: {
          if (changes['fullName'] != null) 'full_name': changes['fullName'],
          if (changes['jerseyName'] != null)
            'jersey_name': changes['jerseyName'],
          if (changes['jerseyNumber'] != null)
            'jersey_number': changes['jerseyNumber'],
          if (changes['primaryRole'] != null)
            'primary_role': changes['primaryRole'],
          if (changes['battingStyle'] != null)
            'batting_style': changes['battingStyle'],
          if (changes['bowlingStyle'] != null)
            'bowling_style': changes['bowlingStyle'],
          if (changes['battingPosition'] != null)
            'batting_position': changes['battingPosition'],
          if (changes['inspiration'] != null)
            'inspiration': changes['inspiration'],
          'photo_url': ?promotedPhotoRef,
        },
        privateContactFields: {
          if (changes.containsKey('phone')) 'phone': changes['phone'],
          if (changes.containsKey('emergencyContact'))
            'emergency_contact': changes['emergencyContact'],
          if (changes.containsKey('email')) 'email': changes['email'],
        },
      );

      if (promotedPhotoRef != null &&
          _currentUser != null &&
          _currentUser!.uid == req.requestedByUserId) {
        _currentUser = _currentUser!.copyWith(photoUrl: promotedPhotoRef);
        _authCtrl.add(_currentUser);
      }

      if (stagedPhotoRef != null && promotedPhotoRef != null) {
        _mockImages.remove(stagedPhotoRef);
      }
    }

    _notifications.insert(
      0,
      AppNotification(
        id: 'notif_${DateTime.now().millisecondsSinceEpoch}',
        recipientId: req.requestedByUserId ?? '',
        title: decision == EditRequestStatus.approved
            ? 'Profile Update Approved'
            : 'Profile Update Declined',
        body: decision == EditRequestStatus.approved
            ? 'Your profile changes have been approved by Super Admin AK.'
            : 'Your profile update was declined${rejectionReason != null && rejectionReason.isNotEmpty ? ': $rejectionReason' : '.'}',
        type: 'profile_review',
        requestId: req.id,
        createdAt: DateTime.now(),
      ),
    );
    _notificationsCtrl.add(List.unmodifiable(_notifications));
  }

  void _logAudit({
    required String action,
    required String targetId,
    required String targetName,
    String? details,
  }) {
    _auditLogs.insert(
      0,
      AuditLogEntry(
        id: 'aud_${DateTime.now().millisecondsSinceEpoch}',
        action: action,
        actorUid: _currentUser?.uid ?? 'u_ak_33',
        targetPlayerId: targetId,
        newValues: {
          'targetName': targetName,
          'details': ?details,
        },
        timestamp: DateTime.now(),
      ),
    );
    _auditLogsCtrl.add(List.unmodifiable(_auditLogs));
  }

  // --- Matches ---
  Stream<List<CricketMatch>> watchMatches() async* {
    yield List.unmodifiable(_matches);
    yield* _matchesCtrl.stream;
  }

  Stream<CricketMatch?> watchMatch(String matchId) async* {
    yield _matches.where((m) => m.id == matchId).firstOrNull;
    yield* _matchesCtrl.stream.map(
      (list) => list.where((m) => m.id == matchId).firstOrNull,
    );
  }

  Future<String> createMatch({
    required String title,
    required String opponent,
    required String venue,
    required DateTime matchDate,
    required MatchFormat format,
    required int overs,
    required String createdBy,
    String? tossWinner,
    String? tossDecision,
    List<String> playingXiIds = const [],
    List<String> substituteIds = const [],
    String? captainId,
    String? wicketkeeperId,
    List<String> opponentPlayers = const [],
    String? opponentCaptain,
    String? opponentWicketkeeper,
    String? matchNotes,
    String? assignedScorerId,
    String? assignedScorerUserId,
    String? backupScorerId,
    String? backupScorerUserId,
  }) async {
    final id = 'm_${DateTime.now().millisecondsSinceEpoch}';
    final match = CricketMatch(
      id: id,
      title: title,
      opponent: opponent,
      venue: venue,
      matchDate: matchDate,
      format: format,
      overs: overs,
      status: MatchStatus.upcoming,
      tossWinner: tossWinner,
      tossDecision: tossDecision,
      playingXiIds: List.unmodifiable(playingXiIds),
      substituteIds: List.unmodifiable(substituteIds),
      captainId: captainId,
      wicketkeeperId: wicketkeeperId,
      opponentPlayers: List.unmodifiable(opponentPlayers),
      opponentCaptain: opponentCaptain,
      opponentWicketkeeper: opponentWicketkeeper,
      matchNotes: matchNotes,
      assignedScorerId: assignedScorerId,
      assignedScorerUserId: assignedScorerUserId,
      backupScorerId: backupScorerId,
      backupScorerUserId: backupScorerUserId,
      createdBy: createdBy,
      createdAt: DateTime.now(),
    );
    _matches = [match, ..._matches];
    _matchesCtrl.add(List.unmodifiable(_matches));
    return id;
  }

  Future<void> updateMatch({
    required String matchId,
    required String title,
    required String opponent,
    required String venue,
    required DateTime matchDate,
    required MatchFormat format,
    required int overs,
    required MatchStatus status,
    String? tossWinner,
    String? tossDecision,
    List<String>? playingXiIds,
    List<String>? substituteIds,
    String? captainId,
    String? wicketkeeperId,
    List<String>? opponentPlayers,
    String? opponentCaptain,
    String? opponentWicketkeeper,
    String? matchNotes,
    String? assignedScorerId,
    String? assignedScorerUserId,
    String? backupScorerId,
    String? backupScorerUserId,
  }) async {
    final idx = _matches.indexWhere((m) => m.id == matchId);
    if (idx < 0) return;
    final old = _matches[idx];
    _matches[idx] = CricketMatch(
      id: old.id,
      title: title,
      opponent: opponent,
      venue: venue,
      matchDate: matchDate,
      format: format,
      overs: overs,
      status: status,
      tossWinner: tossWinner,
      tossDecision: tossDecision,
      resultSummary: old.resultSummary,
      winnerTeam: old.winnerTeam,
      margin: old.margin,
      playerOfTheMatchId: old.playerOfTheMatchId,
      playerOfTheMatchName: old.playerOfTheMatchName,
      playingXiIds: playingXiIds ?? old.playingXiIds,
      substituteIds: substituteIds ?? old.substituteIds,
      captainId: captainId ?? old.captainId,
      wicketkeeperId: wicketkeeperId ?? old.wicketkeeperId,
      opponentPlayers: opponentPlayers ?? old.opponentPlayers,
      opponentCaptain: opponentCaptain ?? old.opponentCaptain,
      opponentWicketkeeper: opponentWicketkeeper ?? old.opponentWicketkeeper,
      matchNotes: matchNotes ?? old.matchNotes,
      assignedScorerId: assignedScorerId ?? old.assignedScorerId,
      assignedScorerUserId: assignedScorerUserId ?? old.assignedScorerUserId,
      backupScorerId: backupScorerId ?? old.backupScorerId,
      backupScorerUserId: backupScorerUserId ?? old.backupScorerUserId,
      activeScorerUserId: old.activeScorerUserId,
      isSampleData: old.isSampleData,
      createdBy: old.createdBy,
      createdAt: old.createdAt,
      updatedAt: DateTime.now(),
    );
    _matchesCtrl.add(List.unmodifiable(_matches));
  }

  Future<void> updatePlayingXi({
    required String matchId,
    required List<String> playingXiIds,
    required List<String> substituteIds,
    String? captainId,
    String? wicketkeeperId,
  }) async {
    final idx = _matches.indexWhere((m) => m.id == matchId);
    if (idx < 0) return;
    final old = _matches[idx];
    _matches[idx] = CricketMatch(
      id: old.id,
      title: old.title,
      opponent: old.opponent,
      venue: old.venue,
      matchDate: old.matchDate,
      format: old.format,
      overs: old.overs,
      status: old.status,
      tossWinner: old.tossWinner,
      tossDecision: old.tossDecision,
      resultSummary: old.resultSummary,
      winnerTeam: old.winnerTeam,
      margin: old.margin,
      playerOfTheMatchId: old.playerOfTheMatchId,
      playerOfTheMatchName: old.playerOfTheMatchName,
      playingXiIds: List.unmodifiable(playingXiIds),
      substituteIds: List.unmodifiable(substituteIds),
      captainId: captainId,
      wicketkeeperId: wicketkeeperId,
      opponentPlayers: old.opponentPlayers,
      opponentCaptain: old.opponentCaptain,
      opponentWicketkeeper: old.opponentWicketkeeper,
      matchNotes: old.matchNotes,
      assignedScorerId: old.assignedScorerId,
      assignedScorerUserId: old.assignedScorerUserId,
      backupScorerId: old.backupScorerId,
      backupScorerUserId: old.backupScorerUserId,
      activeScorerUserId: old.activeScorerUserId,
      isSampleData: old.isSampleData,
      createdBy: old.createdBy,
      createdAt: old.createdAt,
      updatedAt: DateTime.now(),
    );
    _matchesCtrl.add(List.unmodifiable(_matches));
  }

  Future<void> assignMatchScorer({
    required String matchId,
    String? assignedScorerId,
    String? assignedScorerUserId,
    String? backupScorerId,
    String? backupScorerUserId,
  }) async {
    final idx = _matches.indexWhere((m) => m.id == matchId);
    if (idx < 0) return;
    final old = _matches[idx];
    _matches[idx] = CricketMatch(
      id: old.id,
      title: old.title,
      opponent: old.opponent,
      venue: old.venue,
      matchDate: old.matchDate,
      format: old.format,
      overs: old.overs,
      status: old.status,
      tossWinner: old.tossWinner,
      tossDecision: old.tossDecision,
      resultSummary: old.resultSummary,
      winnerTeam: old.winnerTeam,
      margin: old.margin,
      playerOfTheMatchId: old.playerOfTheMatchId,
      playerOfTheMatchName: old.playerOfTheMatchName,
      playingXiIds: old.playingXiIds,
      substituteIds: old.substituteIds,
      captainId: old.captainId,
      wicketkeeperId: old.wicketkeeperId,
      opponentPlayers: old.opponentPlayers,
      opponentCaptain: old.opponentCaptain,
      opponentWicketkeeper: old.opponentWicketkeeper,
      matchNotes: old.matchNotes,
      assignedScorerId: assignedScorerId,
      assignedScorerUserId: assignedScorerUserId,
      backupScorerId: backupScorerId,
      backupScorerUserId: backupScorerUserId,
      activeScorerUserId: old.activeScorerUserId,
      isSampleData: old.isSampleData,
      createdBy: old.createdBy,
      createdAt: old.createdAt,
      updatedAt: DateTime.now(),
    );
    _logAudit(
      action: 'scorer_assigned',
      targetId: matchId,
      targetName: old.opponent,
      details: 'Primary: ${assignedScorerId ?? 'None'}, Backup: ${backupScorerId ?? 'None'}',
    );
    _matchesCtrl.add(List.unmodifiable(_matches));
  }

  Future<ScorerClaimResult> claimMatchScorer({
    required String matchId,
    required String userId,
    bool force = false,
  }) async {
    final idx = _matches.indexWhere((m) => m.id == matchId);
    if (idx < 0) {
      return const ScorerClaimResult(claimed: false, message: 'Match not found.');
    }
    final old = _matches[idx];
    final user = _currentUser;
    final isAuthorised = (user?.role.isSuperAdmin ?? false) ||
        old.assignedScorerUserId == userId ||
        old.backupScorerUserId == userId;
    if (!isAuthorised) {
      throw StateError('You are not authorised to score this match.');
    }

    if (old.activeScorerUserId != null &&
        old.activeScorerUserId != userId &&
        !force) {
      return ScorerClaimResult(
        claimed: false,
        activeScorerUserId: old.activeScorerUserId,
        message: 'Another authorised scorer is currently active on this match.',
      );
    }

    _matches[idx] = CricketMatch(
      id: old.id,
      title: old.title,
      opponent: old.opponent,
      venue: old.venue,
      matchDate: old.matchDate,
      format: old.format,
      overs: old.overs,
      status: old.status,
      tossWinner: old.tossWinner,
      tossDecision: old.tossDecision,
      resultSummary: old.resultSummary,
      winnerTeam: old.winnerTeam,
      margin: old.margin,
      playerOfTheMatchId: old.playerOfTheMatchId,
      playerOfTheMatchName: old.playerOfTheMatchName,
      playingXiIds: old.playingXiIds,
      substituteIds: old.substituteIds,
      captainId: old.captainId,
      wicketkeeperId: old.wicketkeeperId,
      opponentPlayers: old.opponentPlayers,
      opponentCaptain: old.opponentCaptain,
      opponentWicketkeeper: old.opponentWicketkeeper,
      matchNotes: old.matchNotes,
      assignedScorerId: old.assignedScorerId,
      assignedScorerUserId: old.assignedScorerUserId,
      backupScorerId: old.backupScorerId,
      backupScorerUserId: old.backupScorerUserId,
      activeScorerUserId: userId,
      isSampleData: old.isSampleData,
      createdBy: old.createdBy,
      createdAt: old.createdAt,
      updatedAt: DateTime.now(),
    );
    _logAudit(
      action: force ? 'scorer_handover' : 'scorer_claimed',
      targetId: matchId,
      targetName: old.opponent,
      details: 'Active scorer: $userId',
    );
    _matchesCtrl.add(List.unmodifiable(_matches));
    return ScorerClaimResult(claimed: true, activeScorerUserId: userId);
  }

  Future<bool> renewMatchScorerClaim({
    required String matchId,
    required String userId,
  }) async {
    final idx = _matches.indexWhere((m) => m.id == matchId);
    if (idx < 0) return false;
    final old = _matches[idx];
    return old.activeScorerUserId == userId;
  }

  Future<bool> releaseMatchScorer({
    required String matchId,
    required String userId,
  }) async {
    final idx = _matches.indexWhere((m) => m.id == matchId);
    if (idx < 0) return false;
    final old = _matches[idx];
    if (old.activeScorerUserId != userId) {
      return false;
    }
    _matches[idx] = CricketMatch(
      id: old.id,
      title: old.title,
      opponent: old.opponent,
      venue: old.venue,
      matchDate: old.matchDate,
      format: old.format,
      overs: old.overs,
      status: old.status,
      tossWinner: old.tossWinner,
      tossDecision: old.tossDecision,
      resultSummary: old.resultSummary,
      winnerTeam: old.winnerTeam,
      margin: old.margin,
      playerOfTheMatchId: old.playerOfTheMatchId,
      playerOfTheMatchName: old.playerOfTheMatchName,
      playingXiIds: old.playingXiIds,
      substituteIds: old.substituteIds,
      captainId: old.captainId,
      wicketkeeperId: old.wicketkeeperId,
      opponentPlayers: old.opponentPlayers,
      opponentCaptain: old.opponentCaptain,
      opponentWicketkeeper: old.opponentWicketkeeper,
      matchNotes: old.matchNotes,
      assignedScorerId: old.assignedScorerId,
      assignedScorerUserId: old.assignedScorerUserId,
      backupScorerId: old.backupScorerId,
      backupScorerUserId: old.backupScorerUserId,
      activeScorerUserId: null,
      isSampleData: old.isSampleData,
      createdBy: old.createdBy,
      createdAt: old.createdAt,
      updatedAt: DateTime.now(),
    );
    _matchesCtrl.add(List.unmodifiable(_matches));
    return true;
  }

  Future<void> cancelMatch(String matchId) async {
    final idx = _matches.indexWhere((m) => m.id == matchId);
    if (idx < 0) return;
    final old = _matches[idx];
    _matches[idx] = CricketMatch(
      id: old.id,
      title: old.title,
      opponent: old.opponent,
      venue: old.venue,
      matchDate: old.matchDate,
      format: old.format,
      overs: old.overs,
      status: MatchStatus.cancelled,
      playingXiIds: old.playingXiIds,
      substituteIds: old.substituteIds,
      isSampleData: old.isSampleData,
      createdBy: old.createdBy,
    );
    _matchesCtrl.add(List.unmodifiable(_matches));
  }

  // --- Scoring & Statistics ---
  Stream<List<InningsConfig>> watchInningsConfigs(String matchId) async* {
    yield List.unmodifiable(_inningsConfigs[matchId] ?? const []);
    yield* _inningsCtrl.stream
        .where((id) => id == matchId)
        .map((id) => List.unmodifiable(_inningsConfigs[id] ?? const []));
  }

  Stream<List<DeliveryEvent>> watchDeliveries(String matchId) async* {
    yield List.unmodifiable(_deliveriesByMatch[matchId] ?? const []);
    yield* _deliveriesCtrl.stream
        .where((id) => id == matchId)
        .map((id) => List.unmodifiable(_deliveriesByMatch[id] ?? const []));
  }

  Stream<Map<String, List<DeliveryEvent>>> watchAllDeliveriesByMatch() async* {
    yield Map.unmodifiable(_deliveriesByMatch);
    yield* _deliveriesCtrl.stream
        .map((_) => Map.unmodifiable(_deliveriesByMatch));
  }

  Future<void> setMatchStatus({
    required String matchId,
    required MatchStatus status,
    String? tossWinner,
    String? tossDecision,
  }) async {
    final idx = _matches.indexWhere((m) => m.id == matchId);
    if (idx < 0) return;
    final old = _matches[idx];
    _matches[idx] = CricketMatch(
      id: old.id,
      title: old.title,
      opponent: old.opponent,
      venue: old.venue,
      matchDate: old.matchDate,
      format: old.format,
      overs: old.overs,
      status: status,
      tossWinner: tossWinner ?? old.tossWinner,
      tossDecision: tossDecision ?? old.tossDecision,
      resultSummary: old.resultSummary,
      winnerTeam: old.winnerTeam,
      margin: old.margin,
      playerOfTheMatchId: old.playerOfTheMatchId,
      playerOfTheMatchName: old.playerOfTheMatchName,
      playingXiIds: old.playingXiIds,
      substituteIds: old.substituteIds,
      isSampleData: old.isSampleData,
      createdBy: old.createdBy,
    );
    _matchesCtrl.add(List.unmodifiable(_matches));
  }

  Future<void> saveInningsConfig(InningsConfig config) async {
    final list = List<InningsConfig>.from(
      _inningsConfigs[config.matchId] ?? const [],
    );
    final idx =
        list.indexWhere((c) => c.inningsNumber == config.inningsNumber);
    if (idx >= 0) {
      list[idx] = config;
    } else {
      list.add(config);
    }
    _inningsConfigs[config.matchId] = list;
    _inningsCtrl.add(config.matchId);
  }

  Future<void> syncPendingDeliveries({
    required String matchId,
    required List<DeliveryEvent> upsertEvents,
    required Set<String> deleteIds,
  }) async {
    final list = List<DeliveryEvent>.from(
      _deliveriesByMatch[matchId] ?? const [],
    );
    list.removeWhere((e) => deleteIds.contains(e.id));
    for (final ev in upsertEvents) {
      final idx = list.indexWhere((e) => e.id == ev.id);
      if (idx >= 0) {
        list[idx] = ev;
      } else {
        list.add(ev);
      }
    }
    list.sort((a, b) => a.sequenceNumber.compareTo(b.sequenceNumber));
    _deliveriesByMatch[matchId] = list;
    _deliveriesCtrl.add(matchId);
  }

  Future<void> publishMatchResult({
    required String matchId,
    required String resultSummary,
    required String winnerTeam,
    required String margin,
    required String playerOfTheMatchId,
    required String playerOfTheMatchName,
  }) async {
    final idx = _matches.indexWhere((m) => m.id == matchId);
    if (idx < 0) return;
    final old = _matches[idx];
    _matches[idx] = CricketMatch(
      id: old.id,
      title: old.title,
      opponent: old.opponent,
      venue: old.venue,
      matchDate: old.matchDate,
      format: old.format,
      overs: old.overs,
      status: MatchStatus.completed,
      tossWinner: old.tossWinner,
      tossDecision: old.tossDecision,
      resultSummary: resultSummary,
      winnerTeam: winnerTeam,
      margin: margin,
      playerOfTheMatchId: playerOfTheMatchId,
      playerOfTheMatchName: playerOfTheMatchName,
      playingXiIds: old.playingXiIds,
      substituteIds: old.substituteIds,
      isSampleData: old.isSampleData,
      createdBy: old.createdBy,
    );
    _matchesCtrl.add(List.unmodifiable(_matches));
  }

  // --- Announcements ---
  Stream<List<Announcement>> watchAnnouncements() async* {
    yield List.unmodifiable(_announcements);
    yield* _announcementsCtrl.stream;
  }

  Stream<Set<String>> watchReadAnnouncementIds() async* {
    yield Set.unmodifiable(_readAnnouncementIds);
    yield* _readAnnCtrl.stream;
  }

  void markAnnouncementRead(String id) {
    if (_readAnnouncementIds.add(id)) {
      _readAnnCtrl.add(Set.unmodifiable(_readAnnouncementIds));
    }
  }

  Future<void> createAnnouncement({
    required String title,
    required String description,
    required AnnouncementCategory category,
    required DateTime announcementDate,
    required String publishedBy,
    required String publishedByName,
    DateTime? expiryDate,
    String? matchId,
    bool sendPushNotification = true,
  }) async {
    final ann = Announcement(
      id: 'ann_${DateTime.now().millisecondsSinceEpoch}',
      title: title,
      description: description,
      category: category,
      announcementDate: announcementDate,
      publishedBy: publishedBy,
      publishedByName: publishedByName,
      publishedAt: DateTime.now(),
      expiryDate: expiryDate,
      matchId: matchId,
      sendPushNotification: sendPushNotification,
    );
    _announcements = [ann, ..._announcements];
    _announcementsCtrl.add(List.unmodifiable(_announcements));
  }

  Future<void> updateAnnouncement({
    required String id,
    required String title,
    required String description,
    required AnnouncementCategory category,
    required DateTime announcementDate,
    DateTime? expiryDate,
    String? matchId,
  }) async {
    final idx = _announcements.indexWhere((a) => a.id == id);
    if (idx < 0) return;
    final old = _announcements[idx];
    _announcements[idx] = Announcement(
      id: old.id,
      title: title,
      description: description,
      category: category,
      announcementDate: announcementDate,
      publishedBy: old.publishedBy,
      publishedByName: old.publishedByName,
      publishedAt: old.publishedAt,
      expiryDate: expiryDate,
      imageUrl: old.imageUrl,
      matchId: matchId,
      sendPushNotification: old.sendPushNotification,
    );
    _announcementsCtrl.add(List.unmodifiable(_announcements));
  }

  Future<void> deleteAnnouncement(String id) async {
    _announcements = _announcements.where((a) => a.id != id).toList();
    _announcementsCtrl.add(List.unmodifiable(_announcements));
  }

  // --- Notifications ---
  Stream<List<AppNotification>> watchUserNotifications(String uid) async* {
    yield _notifications
        .where((n) => n.recipientId == uid || n.recipientId == 'all')
        .toList();
    yield* _notificationsCtrl.stream.map(
      (list) => list
          .where((n) => n.recipientId == uid || n.recipientId == 'all')
          .toList(),
    );
  }

  Future<void> markNotificationRead(String id) async {
    final idx = _notifications.indexWhere((n) => n.id == id);
    if (idx < 0) return;
    final old = _notifications[idx];
    _notifications[idx] = AppNotification(
      id: old.id,
      recipientId: old.recipientId,
      title: old.title,
      body: old.body,
      type: old.type,
      requestId: old.requestId,
      isRead: true,
      createdAt: old.createdAt,
    );
    _notificationsCtrl.add(List.unmodifiable(_notifications));
  }

  Future<void> markAllNotificationsRead(String uid) async {
    var changed = false;
    for (var i = 0; i < _notifications.length; i++) {
      final old = _notifications[i];
      if ((old.recipientId == uid || old.recipientId == 'all') && !old.isRead) {
        _notifications[i] = AppNotification(
          id: old.id,
          recipientId: old.recipientId,
          title: old.title,
          body: old.body,
          type: old.type,
          requestId: old.requestId,
          isRead: true,
          createdAt: old.createdAt,
        );
        changed = true;
      }
    }
    if (changed) {
      _notificationsCtrl.add(List.unmodifiable(_notifications));
    }
  }

  // --- Gallery ---
  Stream<List<GalleryItem>> watchGalleryItems() async* {
    yield List.unmodifiable(_galleryItems);
    yield* _galleryCtrl.stream;
  }

  Future<void> uploadGalleryMedia({
    required String title,
    String? caption,
    required GalleryMediaType mediaType,
    required Uint8List bytes,
    required String fileExtension,
    String? matchId,
  }) async {
    final item = GalleryItem(
      id: 'gal_${DateTime.now().millisecondsSinceEpoch}',
      title: title,
      caption: caption,
      mediaType: mediaType,
      mediaUrl: 'mock://gallery/${DateTime.now().millisecondsSinceEpoch}.$fileExtension',
      matchId: matchId,
      uploadedBy: _currentUser?.uid ?? 'u_ak_33',
      createdAt: DateTime.now(),
    );
    _galleryItems = [item, ..._galleryItems];
    _galleryCtrl.add(List.unmodifiable(_galleryItems));
  }

  Future<void> deleteGalleryItem(GalleryItem item) async {
    _galleryItems = _galleryItems.where((g) => g.id != item.id).toList();
    _galleryCtrl.add(List.unmodifiable(_galleryItems));
  }

  // --- Performance Cards ---
  Stream<List<ArchivedPerformanceCard>> watchMatchCards(String matchId) async* {
    yield List.unmodifiable(_archivedCards[matchId] ?? const []);
    yield* _cardsCtrl.stream
        .where((id) => id == matchId)
        .map((id) => List.unmodifiable(_archivedCards[id] ?? const []));
  }

  Future<void> archivePerformanceCard(PerformanceCardData card) async {
    final list = List<ArchivedPerformanceCard>.from(
      _archivedCards[card.match.id] ?? const [],
    );
    list.insert(
      0,
      ArchivedPerformanceCard(
        id: card.cardId,
        matchId: card.match.id,
        playerId: card.player.id,
        cardType: card.type,
        statsSnapshot: {
          'playerName': card.player.displayName,
          'jerseyNumber': card.player.jerseyNumber,
          'runs': card.performance.runsScored,
          'balls': card.performance.ballsFaced,
          'fours': card.performance.fours,
          'sixes': card.performance.sixes,
          'wickets': card.performance.wicketsTaken,
          'runsConceded': card.performance.runsConceded,
          'catches': card.performance.catches,
        },
        createdAt: DateTime.now(),
      ),
    );
    _archivedCards[card.match.id] = list;
    _cardsCtrl.add(card.match.id);
  }
}
