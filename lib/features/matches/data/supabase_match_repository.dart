import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/notifications/push_notification_service.dart';
import '../domain/cricket_match.dart';
import 'match_repository.dart';

/// Builds a stable, cross-restart deterministic idempotency key for match
/// schedule/status notifications without relying on Dart `String.hashCode`.
@visibleForTesting
String buildMatchNotificationIdempotencyKey({
  required String kind,
  required String matchId,
  required DateTime matchDateUtc,
  String? venue,
}) {
  final ts = matchDateUtc.toUtc().millisecondsSinceEpoch;
  final cleanVenue = venue?.trim().toLowerCase() ?? '';
  if (cleanVenue.isEmpty) {
    return '$kind:$matchId:$ts';
  }
  return '$kind:$matchId:$ts:${Uri.encodeComponent(cleanVenue)}';
}

class SupabaseMatchRepository implements MatchRepository {
  SupabaseMatchRepository({required this.client});

  final SupabaseClient client;

  @override
  Stream<List<CricketMatch>> watchMatches() {
    return client
        .from('matches')
        .stream(primaryKey: ['id'])
        .order('match_date', ascending: true)
        .map((rows) => rows.map(CricketMatch.fromSupabase).toList());
  }

  @override
  Stream<CricketMatch?> watchMatch(String matchId) {
    return client
        .from('matches')
        .stream(primaryKey: ['id'])
        .eq('id', matchId)
        .map(
          (rows) =>
              rows.isEmpty ? null : CricketMatch.fromSupabase(rows.first),
        );
  }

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
  }) async {
    final row = await client
        .from('matches')
        .insert({
          'title': title.trim(),
          'opponent': opponent.trim(),
          'venue': venue.trim(),
          'match_date': matchDate.toUtc().toIso8601String(),
          'format': format.name,
          'overs': overs,
          'status': MatchStatus.upcoming.name,
          'toss_winner': tossWinner,
          'toss_decision': tossDecision,
          'playing_xi_ids': playingXiIds,
          'substitute_ids': substituteIds,
          'captain_id': captainId,
          'wicketkeeper_id': wicketkeeperId,
          'opponent_players': opponentPlayers,
          'opponent_captain': opponentCaptain,
          'opponent_wicketkeeper': opponentWicketkeeper,
          'match_notes': matchNotes,
          'assigned_scorer_id': assignedScorerId,
          'assigned_scorer_user_id': assignedScorerUserId,
          'backup_scorer_id': backupScorerId,
          'backup_scorer_user_id': backupScorerUserId,
          'created_by': client.auth.currentUser?.id ?? createdBy,
        })
        .select('id')
        .single();
    final matchId = row['id'] as String;
    final matchTitle = 'New Match Scheduled: ${title.trim()}';
    final matchBody =
        'BEYOND 11 vs ${opponent.trim()} at ${venue.trim()} ($overs overs).';

    await _notifyActiveTeamMembers(
      matchId: matchId,
      title: matchTitle,
      body: matchBody,
      idempotencyKey: buildMatchNotificationIdempotencyKey(
        kind: 'match_scheduled',
        matchId: matchId,
        matchDateUtc: matchDate,
      ),
    );
    return matchId;
  }

  Future<void> _notifyActiveTeamMembers({
    required String matchId,
    required String title,
    required String body,
    required String idempotencyKey,
  }) async {
    try {
      final users = await client
          .from('users')
          .select('id')
          .eq('is_active', true);
      final activeIds = (users as List<dynamic>)
          .map((u) => u['id'] as String?)
          .whereType<String>()
          .toList();

      if (activeIds.isNotEmpty) {
        final prefs = await client
            .from('notification_preferences')
            .select('user_id, match_scheduled')
            .inFilter('user_id', activeIds);
        final optedOut = (prefs as List<dynamic>)
            .where((p) => p['match_scheduled'] == false)
            .map((p) => p['user_id'] as String?)
            .whereType<String>()
            .toSet();

        final rows = activeIds
            .where((uid) => !optedOut.contains(uid))
            .map(
              (uid) => {
                'recipient_user_id': uid,
                'title': title,
                'body': body,
                'type': 'match_scheduled',
                'reference_id': matchId,
                'is_read': false,
              },
            )
            .toList();
        if (rows.isNotEmpty) {
          await client.from('notifications').insert(rows);
        }
      }
    } catch (e) {
      debugPrint(
        '[B11_PUSH] match in-app notification fan-out failed: ${e.runtimeType}',
      );
    }

    await invokePushNotificationSafely(
      client,
      contextLabel: 'match_scheduled($matchId)',
      body: {
        'type': 'match_scheduled',
        'title': title,
        'body': body,
        'reference_id': matchId,
        'idempotency_key': idempotencyKey,
      },
    );
  }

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
  }) async {
    Map<String, dynamic>? previous;
    try {
      previous = await client
          .from('matches')
          .select('match_date, venue, status')
          .eq('id', matchId)
          .maybeSingle();
    } catch (_) {
      previous = null;
    }

    await client.from('matches').update({
      'title': title.trim(),
      'opponent': opponent.trim(),
      'venue': venue.trim(),
      'match_date': matchDate.toUtc().toIso8601String(),
      'format': format.name,
      'overs': overs,
      'status': status.name,
      'toss_winner': tossWinner,
      'toss_decision': tossDecision,
      'playing_xi_ids': ?playingXiIds,
      'substitute_ids': ?substituteIds,
      'captain_id': ?captainId,
      'wicketkeeper_id': ?wicketkeeperId,
      'opponent_players': ?opponentPlayers,
      'opponent_captain': ?opponentCaptain,
      'opponent_wicketkeeper': ?opponentWicketkeeper,
      'match_notes': ?matchNotes,
      'assigned_scorer_id': ?assignedScorerId,
      'assigned_scorer_user_id': ?assignedScorerUserId,
      'backup_scorer_id': ?backupScorerId,
      'backup_scorer_user_id': ?backupScorerUserId,
    }).eq('id', matchId);

    if (previous != null) {
      final prevStatus = previous['status'] as String?;
      final prevVenue = (previous['venue'] as String?)?.trim();
      final prevDate = DateTime.tryParse(
        previous['match_date'] as String? ?? '',
      )?.toUtc();
      final newDateUtc = matchDate.toUtc();
      final statusChangedToCancelled =
          prevStatus != status.name &&
          (status == MatchStatus.cancelled || status == MatchStatus.abandoned);
      final scheduleChanged =
          (prevDate != null && prevDate != newDateUtc) ||
          (prevVenue != null && prevVenue != venue.trim());

      if (statusChangedToCancelled) {
        final label = status == MatchStatus.cancelled ? 'Cancelled' : 'Abandoned';
        await _notifyActiveTeamMembers(
          matchId: matchId,
          title: 'Match $label: ${title.trim()}',
          body: 'BEYOND 11 vs ${opponent.trim()} has been marked $label.',
          idempotencyKey: buildMatchNotificationIdempotencyKey(
            kind: 'match_${status.name}',
            matchId: matchId,
            matchDateUtc: newDateUtc,
          ),
        );
      } else if (scheduleChanged) {
        await _notifyActiveTeamMembers(
          matchId: matchId,
          title: 'Match Updated: ${title.trim()}',
          body:
              'BEYOND 11 vs ${opponent.trim()} schedule/venue updated to ${venue.trim()}.',
          idempotencyKey: buildMatchNotificationIdempotencyKey(
            kind: 'match_updated',
            matchId: matchId,
            matchDateUtc: newDateUtc,
            venue: venue,
          ),
        );
      }
    }
  }

  @override
  Future<void> updatePlayingXi({
    required String matchId,
    required List<String> playingXiIds,
    required List<String> substituteIds,
    String? captainId,
    String? wicketkeeperId,
  }) async {
    await client.from('matches').update({
      'playing_xi_ids': playingXiIds,
      'substitute_ids': substituteIds,
      'captain_id': captainId,
      'wicketkeeper_id': wicketkeeperId,
    }).eq('id', matchId);
  }

  @override
  Future<void> assignMatchScorer({
    required String matchId,
    String? assignedScorerId,
    String? assignedScorerUserId,
    String? backupScorerId,
    String? backupScorerUserId,
  }) async {
    await client.from('matches').update({
      'assigned_scorer_id': assignedScorerId,
      'assigned_scorer_user_id': assignedScorerUserId,
      'backup_scorer_id': backupScorerId,
      'backup_scorer_user_id': backupScorerUserId,
    }).eq('id', matchId);
  }

  @override
  Future<ScorerClaimResult> claimMatchScorer({
    required String matchId,
    required String userId,
    bool force = false,
  }) async {
    final res = await client.rpc(
      'claim_match_scorer',
      params: {'p_match_id': matchId, 'p_force': force},
    );
    if (res is Map) {
      return ScorerClaimResult(
        claimed: res['claimed'] as bool? ?? false,
        activeScorerUserId: res['active_scorer_user_id'] as String?,
        message: res['message'] as String?,
      );
    }
    return const ScorerClaimResult(claimed: true);
  }

  @override
  Future<bool> renewMatchScorerClaim({
    required String matchId,
    required String userId,
  }) async {
    final res = await client.rpc(
      'renew_match_scorer_claim',
      params: {'p_match_id': matchId},
    );
    return res == true;
  }

  @override
  Future<bool> releaseMatchScorer({
    required String matchId,
    required String userId,
  }) async {
    final res = await client.rpc(
      'release_match_scorer',
      params: {'p_match_id': matchId},
    );
    return res == true;
  }

  @override
  Future<void> cancelMatch(String matchId) async {
    await client
        .from('matches')
        .update({'status': MatchStatus.cancelled.name}).eq('id', matchId);
  }
}
