import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/notifications/push_notification_service.dart';

import '../../../core/constants/app_constants.dart';
import '../../matches/domain/cricket_match.dart';
import '../domain/delivery_event.dart';
import 'scoring_repository.dart';

class SupabaseScoringRepository implements ScoringRepository {
  SupabaseScoringRepository({required this.client});

  final SupabaseClient client;

  @override
  Stream<List<InningsConfig>> watchInningsConfigs(String matchId) {
    return client
        .from('innings')
        .stream(primaryKey: ['id'])
        .eq('match_id', matchId)
        .order('innings_number', ascending: true)
        .map((rows) => rows.map(InningsConfig.fromSupabase).toList());
  }

  @override
  Stream<List<DeliveryEvent>> watchDeliveries(String matchId) {
    return client
        .from('deliveries')
        .stream(primaryKey: ['id'])
        .eq('match_id', matchId)
        .order('sequence_number', ascending: true)
        .map((rows) => rows.map(DeliveryEvent.fromSupabase).toList());
  }

  @override
  Future<void> setMatchStatus({
    required String matchId,
    required MatchStatus status,
    String? tossWinner,
    String? tossDecision,
  }) async {
    await client.from('matches').update({
      'status': status.name,
      'toss_winner': ?tossWinner,
      'toss_decision': ?tossDecision,
    }).eq('id', matchId);

    if (status == MatchStatus.live) {
      await invokePushNotificationSafely(
        client,
        contextLabel: 'match_live($matchId)',
        body: {
          'type': 'match_live',
          'title': 'BEYOND 11 Match Live!',
          'body': 'Live scoring has started. Open BEYOND 11 for ball-by-ball updates.',
          'reference_id': matchId,
          'idempotency_key': 'match_live:$matchId',
        },
      );
    }
  }

  @override
  Future<void> saveInningsConfig(InningsConfig config) async {
    await client.from('innings').upsert(
          config.toSupabase(),
          onConflict: 'id',
        );
  }

  @override
  Future<void> syncPendingDeliveries({
    required String matchId,
    required List<DeliveryEvent> upsertEvents,
    required Set<String> deleteIds,
  }) async {
    if (upsertEvents.isNotEmpty) {
      // Ensure parent innings rows exist before upserting deliveries to
      // satisfy composite FK (match_id, innings_number) -> innings.
      final neededInnings = upsertEvents.map((e) => e.inningsNumber).toSet();
      final existingRows = await client
          .from('innings')
          .select('innings_number')
          .eq('match_id', matchId);
      final existingInnings = existingRows
          .map((r) => (r['innings_number'] as num).toInt())
          .toSet();
      final missingInnings = neededInnings.difference(existingInnings);

      if (missingInnings.isNotEmpty) {
        final matchRow = await client
            .from('matches')
            .select('opponent, overs')
            .eq('id', matchId)
            .maybeSingle();
        final opponent = matchRow?['opponent'] as String? ?? 'Opponent';
        final overs = (matchRow?['overs'] as num?)?.toInt() ?? 20;

        final defaultInnings = missingInnings.map((innNum) {
          final isInn1 = innNum == 1;
          return InningsConfig(
            matchId: matchId,
            inningsNumber: innNum,
            battingTeamName: isInn1 ? AppConstants.appName : opponent,
            bowlingTeamName: isInn1 ? opponent : AppConstants.appName,
            maxOvers: overs,
          ).toSupabase();
        }).toList();

        await client.from('innings').upsert(
              defaultInnings,
              onConflict: 'id',
            );
      }

      await client.from('deliveries').upsert(
            upsertEvents.map((e) => e.toSupabase()).toList(),
            onConflict: 'id',
          );
    }

    if (deleteIds.isNotEmpty) {
      await client
          .from('deliveries')
          .delete()
          .inFilter('id', deleteIds.toList());
    }
  }

  @override
  Future<void> publishMatchResult({
    required String matchId,
    required String resultSummary,
    required String winnerTeam,
    required String margin,
    required String playerOfTheMatchId,
    required String playerOfTheMatchName,
  }) async {
    await client.rpc(
      'publish_match_result',
      params: {
        'p_match_id': matchId,
        'p_result_summary': resultSummary,
        'p_winner_team': winnerTeam,
        'p_margin': margin,
        'p_potm_player_id':
            playerOfTheMatchId.isEmpty ? null : playerOfTheMatchId,
        'p_potm_name': playerOfTheMatchName,
      },
    );

    await invokePushNotificationSafely(
      client,
      contextLabel: 'match_result($matchId)',
      body: {
        'type': 'match_result',
        'title': 'Match Result Published',
        'body': resultSummary.trim().isNotEmpty
            ? resultSummary.trim()
            : 'Match completed. Open BEYOND 11 to view the scorecard.',
        'reference_id': matchId,
        'idempotency_key': 'match_result:$matchId',
      },
    );
  }
}
