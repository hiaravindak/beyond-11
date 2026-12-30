/// Shared canonical option lists for BEYOND 11 player profiles so Admin and
/// Player forms use identical structured values.
abstract final class PlayerProfileOptions {
  static const List<String> primaryRoles = [
    'Batter',
    'Bowler',
    'All-Rounder',
    'Wicketkeeper-Batter',
    'Wicketkeeper',
  ];

  static const List<String> battingStyles = [
    'Right Handed',
    'Left Handed',
  ];

  static const List<String> bowlingStyles = [
    'Right-arm Fast',
    'Right-arm Medium',
    'Right-arm Off-Spin',
    'Right-arm Leg-Spin',
    'Left-arm Fast',
    'Left-arm Medium',
    'Left-arm Orthodox',
    'Left-arm Chinaman',
    'Does Not Bowl',
  ];

  static const List<String> battingPositions = [
    'Opener',
    'Top Order',
    'No. 3',
    'No. 4',
    'Middle Order',
    'Finisher',
    'Lower Order',
  ];

  static List<String> withCurrent(List<String> base, String current) {
    final trimmed = current.trim();
    if (trimmed.isEmpty || base.contains(trimmed)) return base;
    return [trimmed, ...base];
  }

  /// Normalizes spacing/hyphenation variants such as "Wicket Keeper Batter"
  /// to the canonical label "Wicketkeeper-Batter".
  static String normalizePrimaryRole(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'All-Rounder';
    final compact = trimmed.toLowerCase().replaceAll(RegExp(r'[\s\-_]+'), '');
    return switch (compact) {
      'batter' => 'Batter',
      'bowler' => 'Bowler',
      'allrounder' => 'All-Rounder',
      'wicketkeeperbatter' => 'Wicketkeeper-Batter',
      'wicketkeeper' => 'Wicketkeeper',
      _ => trimmed,
    };
  }

  static bool matchesRoleFilter(String playerRole, String filterRole) {
    if (filterRole == 'All') return true;
    return normalizePrimaryRole(playerRole).toLowerCase() ==
        normalizePrimaryRole(filterRole).toLowerCase();
  }
}

/// Publicly visible BEYOND 11 player profile and aggregated match statistics.
///
/// Private contact fields live separately in [PrivatePlayerContact].
class PlayerProfile {
  const PlayerProfile({
    required this.id,
    this.userId,
    this.authorizedEmail,
    required this.fullName,
    required this.jerseyName,
    required this.jerseyNumber,
    required this.primaryRole,
    required this.battingStyle,
    required this.bowlingStyle,
    required this.battingPosition,
    this.dateOfBirth,
    this.inspiration,
    this.photoUrl,
    this.isActive = true,
    this.isSuperAdmin = false,
    this.totalMatches = 0,
    this.totalRuns = 0,
    this.highestScore = 0,
    this.battingAverage = 0.0,
    this.strikeRate = 0.0,
    this.totalWickets = 0,
    this.bowlingAverage = 0.0,
    this.economyRate = 0.0,
    this.bestBowling = '-',
    this.totalCatches = 0,
  });

  final String id;
  final String? userId;
  final String? authorizedEmail;
  final String fullName;
  final String jerseyName;
  final int jerseyNumber;
  final String primaryRole;
  final String battingStyle;
  final String bowlingStyle;
  final String battingPosition;
  final String? dateOfBirth;
  final String? inspiration;
  final String? photoUrl;
  final bool isActive;
  final bool isSuperAdmin;

  /// True when an actual full name has been recorded (not left pending).
  bool get hasFullName => fullName.trim().isNotEmpty;

  /// Best public display name, falling back to [jerseyName] if full name is pending.
  String get displayName => hasFullName ? fullName.trim() : jerseyName;

  /// Preserves leading zeros for single-digit jersey numbers (e.g. `01`, `07`).
  String get formattedJerseyNumber => jerseyNumber.toString().padLeft(2, '0');

  // Aggregated from published match records (default 0 until matches are played).
  final int totalMatches;
  final int totalRuns;
  final int highestScore;
  final double battingAverage;
  final double strikeRate;
  final int totalWickets;
  final double bowlingAverage;
  final double economyRate;
  final String bestBowling;
  final int totalCatches;

  /// Returns true if [authUid] is the linked owner of this player profile.
  bool isOwnedBy(String? authUid) =>
      authUid != null && userId != null && userId == authUid;

  factory PlayerProfile.fromSupabase(Map<String, dynamic> row) {
    return PlayerProfile(
      id: row['id'] as String? ?? '',
      userId: row['user_id'] as String?,
      authorizedEmail: row['authorized_email'] as String?,
      fullName: row['full_name'] as String? ?? 'Unknown Player',
      jerseyName: row['jersey_name'] as String? ??
          (row['full_name'] as String? ?? 'Player'),
      jerseyNumber: (row['jersey_number'] as num?)?.toInt() ?? 0,
      primaryRole: PlayerProfileOptions.normalizePrimaryRole(
        row['primary_role'] as String? ?? 'All-Rounder',
      ),
      battingStyle: row['batting_style'] as String? ?? 'Right Handed',
      bowlingStyle: row['bowling_style'] as String? ?? 'Right-arm Medium',
      battingPosition: row['batting_position'] as String? ?? 'Middle Order',
      dateOfBirth: row['date_of_birth'] as String?,
      inspiration: row['inspiration'] as String?,
      photoUrl: row['photo_url'] as String?,
      isActive: row['is_active'] as bool? ?? true,
      totalMatches: (row['total_matches'] as num?)?.toInt() ?? 0,
      totalRuns: (row['total_runs'] as num?)?.toInt() ?? 0,
      highestScore: (row['highest_score'] as num?)?.toInt() ?? 0,
      battingAverage: (row['batting_average'] as num?)?.toDouble() ?? 0.0,
      strikeRate: (row['strike_rate'] as num?)?.toDouble() ?? 0.0,
      totalWickets: (row['total_wickets'] as num?)?.toInt() ?? 0,
      bowlingAverage: (row['bowling_average'] as num?)?.toDouble() ?? 0.0,
      economyRate: (row['economy_rate'] as num?)?.toDouble() ?? 0.0,
      bestBowling: row['best_bowling'] as String? ?? '-',
      totalCatches: (row['total_catches'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toSupabase() => {
        if (authorizedEmail != null)
          'authorized_email': authorizedEmail!.trim().toLowerCase(),
        'full_name': fullName,
        'jersey_name': jerseyName,
        'jersey_number': jerseyNumber,
        'primary_role': primaryRole,
        'batting_style': battingStyle,
        'bowling_style': bowlingStyle,
        'batting_position': battingPosition,
        'date_of_birth': dateOfBirth,
        'inspiration': inspiration,
        'photo_url': photoUrl,
        'is_active': isActive,
      };
}

/// Private contact record stored at `public.player_private_contacts`.
///
/// Accessible only to the owning player and Super Admin AK.
class PrivatePlayerContact {
  const PrivatePlayerContact({
    this.email,
    this.phone,
    this.emergencyContact,
  });

  final String? email;
  final String? phone;
  final String? emergencyContact;

  factory PrivatePlayerContact.fromMap(Map<String, dynamic>? data) {
    if (data == null) return const PrivatePlayerContact();
    return PrivatePlayerContact(
      email: data['email'] as String?,
      phone: data['phone'] as String?,
      emergencyContact: data['emergencyContact'] as String?,
    );
  }

  factory PrivatePlayerContact.fromSupabase(Map<String, dynamic>? row) {
    if (row == null) return const PrivatePlayerContact();
    return PrivatePlayerContact(
      email: row['email'] as String?,
      phone: row['phone'] as String?,
      emergencyContact: row['emergency_contact'] as String?,
    );
  }

  Map<String, dynamic> toSupabase(String playerId) => {
        'player_id': playerId,
        'email': email,
        'phone': phone,
        'emergency_contact': emergencyContact,
      };
}
