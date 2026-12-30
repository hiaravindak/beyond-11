import '../domain/cricket_match.dart';

class ScorerClaimResult {
  const ScorerClaimResult({
    required this.claimed,
    this.activeScorerUserId,
    this.message,
  });

  final bool claimed;
  final String? activeScorerUserId;
  final String? message;
}

abstract interface class MatchRepository {
  Stream<List<CricketMatch>> watchMatches();
  Stream<CricketMatch?> watchMatch(String matchId);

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
  });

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
  });

  Future<void> updatePlayingXi({
    required String matchId,
    required List<String> playingXiIds,
    required List<String> substituteIds,
    String? captainId,
    String? wicketkeeperId,
  });

  Future<void> assignMatchScorer({
    required String matchId,
    String? assignedScorerId,
    String? assignedScorerUserId,
    String? backupScorerId,
    String? backupScorerUserId,
  });

  Future<ScorerClaimResult> claimMatchScorer({
    required String matchId,
    required String userId,
    bool force = false,
  });

  Future<bool> renewMatchScorerClaim({
    required String matchId,
    required String userId,
  });

  Future<bool> releaseMatchScorer({
    required String matchId,
    required String userId,
  });

  Future<void> cancelMatch(String matchId);
}

class UnconfiguredMatchRepository implements MatchRepository {
  @override
  Stream<List<CricketMatch>> watchMatches() => Stream.value(const []);

  @override
  Stream<CricketMatch?> watchMatch(String matchId) => Stream.value(null);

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
  }) async =>
      '';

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
  }) async {}

  @override
  Future<void> updatePlayingXi({
    required String matchId,
    required List<String> playingXiIds,
    required List<String> substituteIds,
    String? captainId,
    String? wicketkeeperId,
  }) async {}

  @override
  Future<void> assignMatchScorer({
    required String matchId,
    String? assignedScorerId,
    String? assignedScorerUserId,
    String? backupScorerId,
    String? backupScorerUserId,
  }) async {}

  @override
  Future<ScorerClaimResult> claimMatchScorer({
    required String matchId,
    required String userId,
    bool force = false,
  }) async =>
      const ScorerClaimResult(claimed: true);

  @override
  Future<bool> renewMatchScorerClaim({
    required String matchId,
    required String userId,
  }) async =>
      true;

  @override
  Future<bool> releaseMatchScorer({
    required String matchId,
    required String userId,
  }) async =>
      true;

  @override
  Future<void> cancelMatch(String matchId) async {}
}
