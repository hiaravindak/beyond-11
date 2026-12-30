import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/announcements/data/announcement_repository.dart';
import '../../features/announcements/domain/announcement.dart';
import '../../features/auth/data/auth_repository.dart';
import '../../features/auth/domain/app_user.dart';
import '../../features/gallery/data/gallery_repository.dart';
import '../../features/gallery/domain/gallery_item.dart';
import '../../features/matches/data/match_repository.dart';
import '../../features/matches/domain/cricket_match.dart';
import '../../features/notifications/data/notification_repository.dart';
import '../../features/notifications/domain/app_notification.dart';
import '../../features/performance_cards/data/performance_card_repository.dart';
import '../../features/performance_cards/domain/performance_card_data.dart';
import '../../features/players/data/player_repository.dart';
import '../../features/players/domain/audit_log_entry.dart';
import '../../features/players/domain/player_profile.dart';
import '../../features/players/domain/profile_edit_request.dart';
import '../../features/scoring/data/scoring_repository.dart';
import '../../features/scoring/domain/delivery_event.dart';
import '../../features/statistics/data/statistics_repository.dart';
import 'mock_club_store.dart';

/// Shared singleton-like provider for the local/mock club store.
final mockClubStoreProvider = Provider<MockClubStore>((ref) {
  return MockClubStore();
});

class MockAuthRepository implements AuthRepository {
  MockAuthRepository(this._store);
  final MockClubStore _store;

  @override
  Stream<AppUser?> authStateChanges() => _store.watchAuth();

  @override
  Future<bool> signInWithGoogle() async {
    throw const AuthFailure(
      'Google Sign-In requires Supabase configuration. Use Player Identity Sign-In.',
    );
  }

  Future<AppUser> signInWithPlayer({
    required String playerId,
    required String password,
  }) async {
    try {
      return await _store.signInWithPlayer(
        playerId: playerId,
        password: password,
      );
    } on StateError catch (e) {
      throw AuthFailure(e.message);
    }
  }

  Future<void> changePassword({
    required String playerId,
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      await _store.changePassword(
        playerId: playerId,
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
    } on StateError catch (e) {
      throw AuthFailure(e.message);
    }
  }

  @override
  Future<void> signOut() => _store.signOut();
}

class MockPlayerRepository implements PlayerRepository {
  MockPlayerRepository(this._store);
  final MockClubStore _store;

  @override
  Stream<List<PlayerProfile>> watchPlayers() => _store.watchPlayers();

  @override
  Stream<PlayerProfile?> watchPlayer(String playerId) =>
      _store.watchPlayer(playerId);

  @override
  Stream<PrivatePlayerContact> watchPrivateContact(String playerId) =>
      _store.watchPrivateContact(playerId);

  @override
  Stream<List<ProfileEditRequest>> watchPlayerEditRequests(String playerId) =>
      _store.watchPlayerEditRequests(playerId);

  @override
  Stream<List<ProfileEditRequest>> watchAllEditRequests() =>
      _store.watchAllEditRequests();

  @override
  Stream<List<AuditLogEntry>> watchAuditLogs() => _store.watchAuditLogs();

  @override
  Future<void> submitProfileEditRequest({
    required PlayerProfile currentProfile,
    required PrivatePlayerContact currentContact,
    required Map<String, dynamic> proposedChanges,
    Uint8List? stagedPhotoBytes,
    String? stagedPhotoExtension,
  }) =>
      _store.submitProfileEditRequest(
        currentProfile: currentProfile,
        currentContact: currentContact,
        proposedChanges: proposedChanges,
        stagedPhotoBytes: stagedPhotoBytes,
        stagedPhotoExtension: stagedPhotoExtension,
      );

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
  }) =>
      _store.createPlayerAccount(
        email: email,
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

  @override
  Future<void> setPlayerAccess({
    required String uid,
    required bool isActive,
  }) =>
      _store.setPlayerAccess(uid: uid, isActive: isActive);

  @override
  Future<void> reviewProfileEditRequest({
    required String requestId,
    required EditRequestStatus decision,
    String? rejectionReason,
  }) =>
      _store.reviewProfileEditRequest(
        requestId: requestId,
        decision: decision,
        rejectionReason: rejectionReason,
      );

  @override
  Future<void> updatePlayerDirect({
    required String playerId,
    required Map<String, dynamic> publicFields,
    Map<String, dynamic>? privateContactFields,
    Uint8List? photoBytes,
  }) =>
      _store.updatePlayerDirect(
        playerId: playerId,
        publicFields: publicFields,
        privateContactFields: privateContactFields,
      );

  @override
  Future<void> deletePlayer(String playerId) => _store.deletePlayer(playerId);
}

class MockMatchRepository implements MatchRepository {
  MockMatchRepository(this._store);
  final MockClubStore _store;

  @override
  Stream<List<CricketMatch>> watchMatches() => _store.watchMatches();

  @override
  Stream<CricketMatch?> watchMatch(String matchId) =>
      _store.watchMatch(matchId);

  @override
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
  }) =>
      _store.createMatch(
        title: title,
        opponent: opponent,
        venue: venue,
        matchDate: matchDate,
        format: format,
        overs: overs,
        createdBy: createdBy,
        tossWinner: tossWinner,
        tossDecision: tossDecision,
        playingXiIds: playingXiIds,
        substituteIds: substituteIds,
        captainId: captainId,
        wicketkeeperId: wicketkeeperId,
        opponentPlayers: opponentPlayers,
        opponentCaptain: opponentCaptain,
        opponentWicketkeeper: opponentWicketkeeper,
        matchNotes: matchNotes,
        assignedScorerId: assignedScorerId,
        assignedScorerUserId: assignedScorerUserId,
        backupScorerId: backupScorerId,
        backupScorerUserId: backupScorerUserId,
      );

  @override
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
  }) =>
      _store.updateMatch(
        matchId: matchId,
        title: title,
        opponent: opponent,
        venue: venue,
        matchDate: matchDate,
        format: format,
        overs: overs,
        status: status,
        tossWinner: tossWinner,
        tossDecision: tossDecision,
        playingXiIds: playingXiIds,
        substituteIds: substituteIds,
        captainId: captainId,
        wicketkeeperId: wicketkeeperId,
        opponentPlayers: opponentPlayers,
        opponentCaptain: opponentCaptain,
        opponentWicketkeeper: opponentWicketkeeper,
        matchNotes: matchNotes,
        assignedScorerId: assignedScorerId,
        assignedScorerUserId: assignedScorerUserId,
        backupScorerId: backupScorerId,
        backupScorerUserId: backupScorerUserId,
      );

  @override
  Future<void> updatePlayingXi({
    required String matchId,
    required List<String> playingXiIds,
    required List<String> substituteIds,
    String? captainId,
    String? wicketkeeperId,
  }) =>
      _store.updatePlayingXi(
        matchId: matchId,
        playingXiIds: playingXiIds,
        substituteIds: substituteIds,
        captainId: captainId,
        wicketkeeperId: wicketkeeperId,
      );

  @override
  Future<void> assignMatchScorer({
    required String matchId,
    String? assignedScorerId,
    String? assignedScorerUserId,
    String? backupScorerId,
    String? backupScorerUserId,
  }) =>
      _store.assignMatchScorer(
        matchId: matchId,
        assignedScorerId: assignedScorerId,
        assignedScorerUserId: assignedScorerUserId,
        backupScorerId: backupScorerId,
        backupScorerUserId: backupScorerUserId,
      );

  @override
  Future<ScorerClaimResult> claimMatchScorer({
    required String matchId,
    required String userId,
    bool force = false,
  }) =>
      _store.claimMatchScorer(
        matchId: matchId,
        userId: userId,
        force: force,
      );

  @override
  Future<bool> renewMatchScorerClaim({
    required String matchId,
    required String userId,
  }) =>
      _store.renewMatchScorerClaim(matchId: matchId, userId: userId);

  @override
  Future<bool> releaseMatchScorer({
    required String matchId,
    required String userId,
  }) =>
      _store.releaseMatchScorer(matchId: matchId, userId: userId);

  @override
  Future<void> cancelMatch(String matchId) => _store.cancelMatch(matchId);
}

class MockScoringRepository implements ScoringRepository {
  MockScoringRepository(this._store);
  final MockClubStore _store;

  @override
  Stream<List<InningsConfig>> watchInningsConfigs(String matchId) =>
      _store.watchInningsConfigs(matchId);

  @override
  Stream<List<DeliveryEvent>> watchDeliveries(String matchId) =>
      _store.watchDeliveries(matchId);

  @override
  Future<void> setMatchStatus({
    required String matchId,
    required MatchStatus status,
    String? tossWinner,
    String? tossDecision,
  }) =>
      _store.setMatchStatus(
        matchId: matchId,
        status: status,
        tossWinner: tossWinner,
        tossDecision: tossDecision,
      );

  @override
  Future<void> saveInningsConfig(InningsConfig config) =>
      _store.saveInningsConfig(config);

  @override
  Future<void> syncPendingDeliveries({
    required String matchId,
    required List<DeliveryEvent> upsertEvents,
    required Set<String> deleteIds,
  }) =>
      _store.syncPendingDeliveries(
        matchId: matchId,
        upsertEvents: upsertEvents,
        deleteIds: deleteIds,
      );

  @override
  Future<void> publishMatchResult({
    required String matchId,
    required String resultSummary,
    required String winnerTeam,
    required String margin,
    required String playerOfTheMatchId,
    required String playerOfTheMatchName,
  }) =>
      _store.publishMatchResult(
        matchId: matchId,
        resultSummary: resultSummary,
        winnerTeam: winnerTeam,
        margin: margin,
        playerOfTheMatchId: playerOfTheMatchId,
        playerOfTheMatchName: playerOfTheMatchName,
      );
}

class MockStatisticsRepository implements StatisticsRepository {
  MockStatisticsRepository(this._store);
  final MockClubStore _store;

  @override
  Stream<Map<String, List<DeliveryEvent>>> watchAllDeliveriesByMatch() =>
      _store.watchAllDeliveriesByMatch();
}

class MockAnnouncementRepository implements AnnouncementRepository {
  MockAnnouncementRepository(this._store);
  final MockClubStore _store;

  @override
  Stream<List<Announcement>> watchAnnouncements() =>
      _store.watchAnnouncements();

  @override
  Future<void> createAnnouncement({
    required String title,
    required String description,
    required AnnouncementCategory category,
    required DateTime announcementDate,
    required String publishedBy,
    required String publishedByName,
    DateTime? expiryDate,
    Uint8List? imageBytes,
    String? matchId,
    bool sendPushNotification = true,
  }) =>
      _store.createAnnouncement(
        title: title,
        description: description,
        category: category,
        announcementDate: announcementDate,
        publishedBy: publishedBy,
        publishedByName: publishedByName,
        expiryDate: expiryDate,
        matchId: matchId,
        sendPushNotification: sendPushNotification,
      );

  @override
  Future<void> updateAnnouncement({
    required String id,
    required String title,
    required String description,
    required AnnouncementCategory category,
    required DateTime announcementDate,
    DateTime? expiryDate,
    Uint8List? newImageBytes,
    String? matchId,
  }) =>
      _store.updateAnnouncement(
        id: id,
        title: title,
        description: description,
        category: category,
        announcementDate: announcementDate,
        expiryDate: expiryDate,
        matchId: matchId,
      );

  @override
  Future<void> deleteAnnouncement(String id) => _store.deleteAnnouncement(id);
}

class MockNotificationRepository implements NotificationRepository {
  MockNotificationRepository(this._store);
  final MockClubStore _store;

  @override
  Stream<List<AppNotification>> watchUserNotifications(String uid) =>
      _store.watchUserNotifications(uid);

  @override
  Future<void> markAsRead(String notificationId) =>
      _store.markNotificationRead(notificationId);

  @override
  Future<void> markAllAsRead(String uid) =>
      _store.markAllNotificationsRead(uid);
}

class MockGalleryRepository implements GalleryRepository {
  MockGalleryRepository(this._store);
  final MockClubStore _store;

  @override
  Stream<List<GalleryItem>> watchGalleryItems() => _store.watchGalleryItems();

  @override
  Future<void> uploadMedia({
    required String title,
    String? caption,
    required GalleryMediaType mediaType,
    required Uint8List bytes,
    required String fileExtension,
    String? matchId,
  }) =>
      _store.uploadGalleryMedia(
        title: title,
        caption: caption,
        mediaType: mediaType,
        bytes: bytes,
        fileExtension: fileExtension,
        matchId: matchId,
      );

  @override
  Future<void> deleteItem(GalleryItem item) => _store.deleteGalleryItem(item);
}

class MockPerformanceCardRepository implements PerformanceCardRepository {
  MockPerformanceCardRepository(this._store);
  final MockClubStore _store;

  @override
  Stream<List<ArchivedPerformanceCard>> watchMatchCards(String matchId) =>
      _store.watchMatchCards(matchId);

  @override
  Future<void> archiveCard({
    required PerformanceCardData card,
    required Uint8List pngBytes,
  }) =>
      _store.archivePerformanceCard(card);
}
