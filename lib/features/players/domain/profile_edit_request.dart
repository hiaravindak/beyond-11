enum EditRequestStatus {
  pending,
  approved,
  rejected;

  static EditRequestStatus fromString(String? value) {
    return switch (value) {
      'approved' => EditRequestStatus.approved,
      'rejected' => EditRequestStatus.rejected,
      _ => EditRequestStatus.pending,
    };
  }

  String get label => switch (this) {
        EditRequestStatus.pending => 'Pending',
        EditRequestStatus.approved => 'Approved',
        EditRequestStatus.rejected => 'Rejected',
      };
}

/// Represents a player's submitted profile modification request awaiting
/// Super Admin AK's approval or rejection.
class ProfileEditRequest {
  const ProfileEditRequest({
    required this.id,
    required this.playerId,
    required this.playerName,
    required this.previousValues,
    required this.changes,
    required this.status,
    this.requestedByUserId,
    this.playerPhotoUrl,
    this.submittedAt,
    this.reviewedBy,
    this.reviewedAt,
    this.rejectionReason,
  });

  final String id;
  final String playerId;
  final String? requestedByUserId;
  final String playerName;
  final String? playerPhotoUrl;
  final Map<String, dynamic> previousValues;
  final Map<String, dynamic> changes;
  final EditRequestStatus status;
  final DateTime? submittedAt;
  final String? reviewedBy;
  final DateTime? reviewedAt;
  final String? rejectionReason;

  factory ProfileEditRequest.fromSupabase(Map<String, dynamic> row) {
    return ProfileEditRequest(
      id: row['id'] as String? ?? '',
      playerId: row['player_id'] as String? ?? '',
      requestedByUserId: row['requested_by_user_id'] as String?,
      playerName: row['player_name'] as String? ?? 'Unknown Player',
      playerPhotoUrl: row['player_photo_url'] as String?,
      previousValues: Map<String, dynamic>.from(
        row['previous_values'] as Map? ?? const {},
      ),
      changes: Map<String, dynamic>.from(
        row['changes'] as Map? ?? const {},
      ),
      status: EditRequestStatus.fromString(row['status'] as String?),
      submittedAt: row['submitted_at'] != null
          ? DateTime.tryParse(row['submitted_at'] as String)
          : null,
      reviewedBy: row['reviewed_by'] as String?,
      reviewedAt: row['reviewed_at'] != null
          ? DateTime.tryParse(row['reviewed_at'] as String)
          : null,
      rejectionReason: row['rejection_reason'] as String?,
    );
  }
}

/// Computes only the fields that actually changed between [original] and [proposed].
({Map<String, dynamic> previousValues, Map<String, dynamic> changes})
    computeProfileDiff({
  required Map<String, dynamic> original,
  required Map<String, dynamic> proposed,
}) {
  final prev = <String, dynamic>{};
  final next = <String, dynamic>{};

  for (final entry in proposed.entries) {
    final oldVal = original[entry.key];
    final newVal = entry.value;
    if (oldVal != newVal) {
      prev[entry.key] = oldVal;
      next[entry.key] = newVal;
    }
  }

  return (previousValues: prev, changes: next);
}
