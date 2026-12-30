enum ExtraType {
  none('Legal'),
  wide('Wide'),
  noBall('No Ball'),
  bye('Bye'),
  legBye('Leg Bye');

  const ExtraType(this.label);
  final String label;

  static ExtraType fromString(String? value) {
    return ExtraType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => ExtraType.none,
    );
  }
}

enum DismissalType {
  bowled('Bowled', true),
  caught('Caught', true),
  lbw('LBW', true),
  runOut('Run Out', false),
  stumped('Stumped', true),
  hitWicket('Hit Wicket', true),
  retiredOut('Retired Out', false),
  retiredHurt('Retired Hurt', false),
  other('Other', false);

  const DismissalType(this.label, this.creditsBowler);
  final String label;
  final bool creditsBowler;

  static DismissalType fromString(String? value) {
    return DismissalType.values.firstWhere(
      (d) => d.name == value,
      orElse: () => DismissalType.bowled,
    );
  }
}

/// Immutable ball-by-ball delivery event.
///
/// Using a deterministic [id] (`${matchId}_inn${inningsNumber}_seq$sequenceNumber`)
/// makes Firestore writes idempotent and prevents duplicates during offline sync.
class DeliveryEvent {
  const DeliveryEvent({
    required this.id,
    required this.matchId,
    required this.inningsNumber,
    required this.sequenceNumber,
    required this.strikerId,
    required this.strikerName,
    required this.nonStrikerId,
    required this.nonStrikerName,
    required this.bowlerId,
    required this.bowlerName,
    this.runsOffBat = 0,
    this.extraType = ExtraType.none,
    this.extraRuns = 0,
    this.isWicket = false,
    this.dismissalType,
    this.dismissedBatterId,
    this.dismissedBatterName,
    this.fielderId,
    this.fielderName,
    this.commentary,
    required this.createdAt,
  });

  final String id;
  final String matchId;
  final int inningsNumber;
  final int sequenceNumber;
  final String strikerId;
  final String strikerName;
  final String nonStrikerId;
  final String nonStrikerName;
  final String bowlerId;
  final String bowlerName;
  final int runsOffBat;
  final ExtraType extraType;
  final int extraRuns;
  final bool isWicket;
  final DismissalType? dismissalType;
  final String? dismissedBatterId;
  final String? dismissedBatterName;
  final String? fielderId;
  final String? fielderName;
  final String? commentary;
  final DateTime createdAt;

  static String buildId(String matchId, int inningsNumber, int sequenceNumber) =>
      '${matchId}_inn${inningsNumber}_seq$sequenceNumber';

  bool get isLegalDelivery =>
      extraType != ExtraType.wide && extraType != ExtraType.noBall;

  int get totalRunsOnBall => runsOffBat + extraRuns;

  /// Byes and leg-byes are NOT charged to the bowler's runs conceded.
  int get runsChargedToBowler {
    if (extraType == ExtraType.bye || extraType == ExtraType.legBye) {
      return 0;
    }
    if (extraType == ExtraType.noBall) {
      return 1 + runsOffBat;
    }
    return runsOffBat + extraRuns;
  }

  /// Runs that determine batter strike rotation on this delivery.
  int get strikeRotationRuns {
    if (extraType == ExtraType.wide) {
      return (extraRuns - 1).clamp(0, 10);
    }
    if (extraType == ExtraType.noBall) {
      return runsOffBat + (extraRuns - 1).clamp(0, 10);
    }
    return totalRunsOnBall;
  }

  String get shortBadge {
    if (isWicket) return 'W';
    return switch (extraType) {
      ExtraType.wide => extraRuns > 1 ? '${extraRuns}wd' : 'wd',
      ExtraType.noBall => runsOffBat > 0 ? '${runsOffBat}nb' : 'nb',
      ExtraType.bye => '${extraRuns}b',
      ExtraType.legBye => '${extraRuns}lb',
      ExtraType.none => runsOffBat == 0 ? '•' : '$runsOffBat',
    };
  }

  DeliveryEvent copyWith({
    String? strikerId,
    String? strikerName,
    String? nonStrikerId,
    String? nonStrikerName,
    String? bowlerId,
    String? bowlerName,
    int? runsOffBat,
    ExtraType? extraType,
    int? extraRuns,
    bool? isWicket,
    DismissalType? dismissalType,
    String? dismissedBatterId,
    String? dismissedBatterName,
    String? fielderId,
    String? fielderName,
    String? commentary,
  }) {
    return DeliveryEvent(
      id: id,
      matchId: matchId,
      inningsNumber: inningsNumber,
      sequenceNumber: sequenceNumber,
      strikerId: strikerId ?? this.strikerId,
      strikerName: strikerName ?? this.strikerName,
      nonStrikerId: nonStrikerId ?? this.nonStrikerId,
      nonStrikerName: nonStrikerName ?? this.nonStrikerName,
      bowlerId: bowlerId ?? this.bowlerId,
      bowlerName: bowlerName ?? this.bowlerName,
      runsOffBat: runsOffBat ?? this.runsOffBat,
      extraType: extraType ?? this.extraType,
      extraRuns: extraRuns ?? this.extraRuns,
      isWicket: isWicket ?? this.isWicket,
      dismissalType: dismissalType ?? this.dismissalType,
      dismissedBatterId: dismissedBatterId ?? this.dismissedBatterId,
      dismissedBatterName: dismissedBatterName ?? this.dismissedBatterName,
      fielderId: fielderId ?? this.fielderId,
      fielderName: fielderName ?? this.fielderName,
      commentary: commentary ?? this.commentary,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'matchId': matchId,
        'inningsNumber': inningsNumber,
        'sequenceNumber': sequenceNumber,
        'strikerId': strikerId,
        'strikerName': strikerName,
        'nonStrikerId': nonStrikerId,
        'nonStrikerName': nonStrikerName,
        'bowlerId': bowlerId,
        'bowlerName': bowlerName,
        'runsOffBat': runsOffBat,
        'extraType': extraType.name,
        'extraRuns': extraRuns,
        'isWicket': isWicket,
        'dismissalType': dismissalType?.name,
        'dismissedBatterId': dismissedBatterId,
        'dismissedBatterName': dismissedBatterName,
        'fielderId': fielderId,
        'fielderName': fielderName,
        'commentary': commentary,
        'createdAt': createdAt.toIso8601String(),
      };

  factory DeliveryEvent.fromJson(Map<String, dynamic> json) {
    return DeliveryEvent(
      id: json['id'] as String,
      matchId: json['matchId'] as String,
      inningsNumber: (json['inningsNumber'] as num).toInt(),
      sequenceNumber: (json['sequenceNumber'] as num).toInt(),
      strikerId: json['strikerId'] as String,
      strikerName: json['strikerName'] as String,
      nonStrikerId: json['nonStrikerId'] as String,
      nonStrikerName: json['nonStrikerName'] as String,
      bowlerId: json['bowlerId'] as String,
      bowlerName: json['bowlerName'] as String,
      runsOffBat: (json['runsOffBat'] as num?)?.toInt() ?? 0,
      extraType: ExtraType.fromString(json['extraType'] as String?),
      extraRuns: (json['extraRuns'] as num?)?.toInt() ?? 0,
      isWicket: json['isWicket'] as bool? ?? false,
      dismissalType: json['dismissalType'] != null
          ? DismissalType.fromString(json['dismissalType'] as String?)
          : null,
      dismissedBatterId: json['dismissedBatterId'] as String?,
      dismissedBatterName: json['dismissedBatterName'] as String?,
      fielderId: json['fielderId'] as String?,
      fielderName: json['fielderName'] as String?,
      commentary: json['commentary'] as String?,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  factory DeliveryEvent.fromSupabase(Map<String, dynamic> row) {
    return DeliveryEvent(
      id: row['id'] as String,
      matchId: row['match_id'] as String,
      inningsNumber: (row['innings_number'] as num).toInt(),
      sequenceNumber: (row['sequence_number'] as num).toInt(),
      strikerId: row['striker_id'] as String,
      strikerName: row['striker_name'] as String,
      nonStrikerId: row['non_striker_id'] as String,
      nonStrikerName: row['non_striker_name'] as String,
      bowlerId: row['bowler_id'] as String,
      bowlerName: row['bowler_name'] as String,
      runsOffBat: (row['runs_off_bat'] as num?)?.toInt() ?? 0,
      extraType: ExtraType.fromString(row['extra_type'] as String?),
      extraRuns: (row['extra_runs'] as num?)?.toInt() ?? 0,
      isWicket: row['is_wicket'] as bool? ?? false,
      dismissalType: row['dismissal_type'] != null
          ? DismissalType.fromString(row['dismissal_type'] as String?)
          : null,
      dismissedBatterId: row['dismissed_batter_id'] as String?,
      dismissedBatterName: row['dismissed_batter_name'] as String?,
      fielderId: row['fielder_id'] as String?,
      fielderName: row['fielder_name'] as String?,
      commentary: row['commentary'] as String?,
      createdAt: row['created_at'] != null
          ? DateTime.tryParse(row['created_at'] as String)?.toLocal() ??
              DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toSupabase() => {
        'id': id,
        'match_id': matchId,
        'innings_number': inningsNumber,
        'sequence_number': sequenceNumber,
        'striker_id': strikerId,
        'striker_name': strikerName,
        'non_striker_id': nonStrikerId,
        'non_striker_name': nonStrikerName,
        'bowler_id': bowlerId,
        'bowler_name': bowlerName,
        'runs_off_bat': runsOffBat,
        'extra_type': extraType.name,
        'extra_runs': extraRuns,
        'is_wicket': isWicket,
        'dismissal_type': dismissalType?.name,
        'dismissed_batter_id': dismissedBatterId,
        'dismissed_batter_name': dismissedBatterName,
        'fielder_id': fielderId,
        'fielder_name': fielderName,
        'commentary': commentary,
        'created_at': createdAt.toUtc().toIso8601String(),
      };
}
