import '../../matches/domain/cricket_match.dart';
import '../domain/delivery_event.dart';

class InningsConfig {
  const InningsConfig({
    required this.matchId,
    required this.inningsNumber,
    required this.battingTeamName,
    required this.bowlingTeamName,
    required this.maxOvers,
    this.target,
    this.isDeclared = false,
  });

  final String matchId;
  final int inningsNumber;
  final String battingTeamName;
  final String bowlingTeamName;
  final int maxOvers;
  final int? target;
  final bool isDeclared;

  String get docId => '${matchId}_inn$inningsNumber';

  factory InningsConfig.fromSupabase(Map<String, dynamic> row) {
    return InningsConfig(
      matchId: row['match_id'] as String? ?? '',
      inningsNumber: (row['innings_number'] as num?)?.toInt() ?? 1,
      battingTeamName: row['batting_team_name'] as String? ?? 'BEYOND 11',
      bowlingTeamName: row['bowling_team_name'] as String? ?? 'Opponent',
      maxOvers: (row['max_overs'] as num?)?.toInt() ?? 20,
      target: (row['target'] as num?)?.toInt(),
      isDeclared: row['is_declared'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toSupabase() => {
        'id': docId,
        'match_id': matchId,
        'innings_number': inningsNumber,
        'batting_team_name': battingTeamName,
        'bowling_team_name': bowlingTeamName,
        'max_overs': maxOvers,
        'target': target,
        'is_declared': isDeclared,
      };
}

abstract interface class ScoringRepository {
  Stream<List<InningsConfig>> watchInningsConfigs(String matchId);
  Stream<List<DeliveryEvent>> watchDeliveries(String matchId);

  Future<void> setMatchStatus({
    required String matchId,
    required MatchStatus status,
    String? tossWinner,
    String? tossDecision,
  });

  Future<void> saveInningsConfig(InningsConfig config);

  Future<void> syncPendingDeliveries({
    required String matchId,
    required List<DeliveryEvent> upsertEvents,
    required Set<String> deleteIds,
  });

  Future<void> publishMatchResult({
    required String matchId,
    required String resultSummary,
    required String winnerTeam,
    required String margin,
    required String playerOfTheMatchId,
    required String playerOfTheMatchName,
  });
}

class UnconfiguredScoringRepository implements ScoringRepository {
  @override
  Stream<List<InningsConfig>> watchInningsConfigs(String matchId) =>
      Stream.value(const []);

  @override
  Stream<List<DeliveryEvent>> watchDeliveries(String matchId) =>
      Stream.value(const []);

  @override
  Future<void> setMatchStatus({
    required String matchId,
    required MatchStatus status,
    String? tossWinner,
    String? tossDecision,
  }) async {}

  @override
  Future<void> saveInningsConfig(InningsConfig config) async {}

  @override
  Future<void> syncPendingDeliveries({
    required String matchId,
    required List<DeliveryEvent> upsertEvents,
    required Set<String> deleteIds,
  }) async {}

  @override
  Future<void> publishMatchResult({
    required String matchId,
    required String resultSummary,
    required String winnerTeam,
    required String margin,
    required String playerOfTheMatchId,
    required String playerOfTheMatchName,
  }) async {}
}
