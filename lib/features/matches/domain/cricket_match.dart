import '../../auth/domain/app_user.dart';

enum MatchFormat {
  overs10('10 Overs', 10),
  overs15('15 Overs', 15),
  overs20('20 Overs', 20),
  overs25('25 Overs', 25),
  custom('Custom Overs', 20);

  const MatchFormat(this.label, this.defaultOvers);
  final String label;
  final int defaultOvers;

  static MatchFormat fromString(String? value) {
    return MatchFormat.values.firstWhere(
      (f) => f.name == value || f.label.toLowerCase() == value?.toLowerCase(),
      orElse: () => MatchFormat.overs20,
    );
  }
}

enum MatchStatus {
  upcoming('Upcoming'),
  live('Live'),
  completed('Completed'),
  abandoned('Abandoned'),
  cancelled('Cancelled');

  const MatchStatus(this.label);
  final String label;

  static MatchStatus fromString(String? value) {
    return MatchStatus.values.firstWhere(
      (s) => s.name == value || s.label.toLowerCase() == value?.toLowerCase(),
      orElse: () => MatchStatus.upcoming,
    );
  }
}

class CricketMatch {
  const CricketMatch({
    required this.id,
    required this.title,
    required this.opponent,
    required this.venue,
    required this.matchDate,
    required this.format,
    required this.overs,
    required this.status,
    this.tossWinner,
    this.tossDecision,
    this.resultSummary,
    this.winnerTeam,
    this.margin,
    this.playerOfTheMatchId,
    this.playerOfTheMatchName,
    this.playingXiIds = const [],
    this.substituteIds = const [],
    this.captainId,
    this.wicketkeeperId,
    this.opponentPlayers = const [],
    this.opponentCaptain,
    this.opponentWicketkeeper,
    this.matchNotes,
    this.assignedScorerId,
    this.assignedScorerUserId,
    this.backupScorerId,
    this.backupScorerUserId,
    this.activeScorerUserId,
    this.isSampleData = false,
    this.createdBy,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String title;
  final String opponent;
  final String venue;
  final DateTime matchDate;
  final MatchFormat format;
  final int overs;
  final MatchStatus status;
  final String? tossWinner;
  final String? tossDecision;
  final String? resultSummary;
  final String? winnerTeam;
  final String? margin;
  final String? playerOfTheMatchId;
  final String? playerOfTheMatchName;

  /// Ordered list of up to 11 player IDs representing the official batting order.
  final List<String> playingXiIds;
  final List<String> substituteIds;
  final String? captainId;
  final String? wicketkeeperId;

  /// Optional opponent squad details (never mixed with BEYOND 11 directory).
  final List<String> opponentPlayers;
  final String? opponentCaptain;
  final String? opponentWicketkeeper;
  final String? matchNotes;

  /// Authorised live scorer & backup scorer (kept separate from Super Admin).
  final String? assignedScorerId;
  final String? assignedScorerUserId;
  final String? backupScorerId;
  final String? backupScorerUserId;
  final String? activeScorerUserId;

  final bool isSampleData;
  final String? createdBy;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// True when exactly 11 unique players are selected for the Playing XI.
  bool get hasValidPlayingXi =>
      playingXiIds.length == 11 && playingXiIds.toSet().length == 11;

  /// True when [user] is Super Admin or an authorised scorer for this match.
  bool canScore(AppUser? user) {
    if (user == null) return false;
    if (user.role.isSuperAdmin) return true;
    return (assignedScorerUserId != null &&
            assignedScorerUserId == user.uid) ||
        (backupScorerUserId != null && backupScorerUserId == user.uid);
  }

  factory CricketMatch.fromSupabase(Map<String, dynamic> row) {
    return CricketMatch(
      id: row['id'] as String? ?? '',
      title: row['title'] as String? ?? 'BEYOND 11 Match',
      opponent: row['opponent'] as String? ?? 'Opponent',
      venue: row['venue'] as String? ?? 'TBD',
      matchDate: row['match_date'] != null
          ? DateTime.parse(row['match_date'] as String).toLocal()
          : DateTime.now(),
      format: MatchFormat.fromString(row['format'] as String?),
      overs: (row['overs'] as num?)?.toInt() ?? 20,
      status: MatchStatus.fromString(row['status'] as String?),
      tossWinner: row['toss_winner'] as String?,
      tossDecision: row['toss_decision'] as String?,
      resultSummary: row['result_summary'] as String?,
      winnerTeam: row['winner_team'] as String?,
      margin: row['margin'] as String?,
      playerOfTheMatchId: row['player_of_the_match_id'] as String?,
      playerOfTheMatchName: row['player_of_the_match_name'] as String?,
      playingXiIds: (row['playing_xi_ids'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      substituteIds: (row['substitute_ids'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      captainId: row['captain_id'] as String?,
      wicketkeeperId: row['wicketkeeper_id'] as String?,
      opponentPlayers: (row['opponent_players'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      opponentCaptain: row['opponent_captain'] as String?,
      opponentWicketkeeper: row['opponent_wicketkeeper'] as String?,
      matchNotes: row['match_notes'] as String?,
      assignedScorerId: row['assigned_scorer_id'] as String?,
      assignedScorerUserId: row['assigned_scorer_user_id'] as String?,
      backupScorerId: row['backup_scorer_id'] as String?,
      backupScorerUserId: row['backup_scorer_user_id'] as String?,
      activeScorerUserId: row['active_scorer_user_id'] as String?,
      createdBy: row['created_by'] as String?,
      createdAt: row['created_at'] != null
          ? DateTime.tryParse(row['created_at'] as String)?.toLocal()
          : null,
      updatedAt: row['updated_at'] != null
          ? DateTime.tryParse(row['updated_at'] as String)?.toLocal()
          : null,
    );
  }

  Map<String, dynamic> toSupabase() => {
        'title': title,
        'opponent': opponent,
        'venue': venue,
        'match_date': matchDate.toUtc().toIso8601String(),
        'format': format.name,
        'overs': overs,
        'status': status.name,
        'toss_winner': tossWinner,
        'toss_decision': tossDecision,
        'result_summary': resultSummary,
        'winner_team': winnerTeam,
        'margin': margin,
        'player_of_the_match_id': playerOfTheMatchId,
        'player_of_the_match_name': playerOfTheMatchName,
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
        if (createdBy != null) 'created_by': createdBy,
      };
}

/// Formats a human-readable countdown string for an upcoming match.
String formatMatchCountdown(DateTime matchDate, DateTime now) {
  final diff = matchDate.difference(now);
  if (diff.isNegative) return 'Started';
  if (diff.inDays >= 1) {
    final hours = diff.inHours % 24;
    return '${diff.inDays}d ${hours}h left';
  }
  if (diff.inHours >= 1) {
    final mins = diff.inMinutes % 60;
    return '${diff.inHours}h ${mins}m left';
  }
  return '${diff.inMinutes}m left';
}
