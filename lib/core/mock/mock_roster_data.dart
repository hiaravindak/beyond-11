import '../../features/announcements/domain/announcement.dart';
import '../../features/gallery/domain/gallery_item.dart';
import '../../features/matches/domain/cricket_match.dart';
import '../../features/notifications/domain/app_notification.dart';
import '../../features/players/domain/player_profile.dart';
import '../../features/scoring/data/scoring_repository.dart';
import '../../features/scoring/domain/delivery_event.dart';

/// Official 14-player BEYOND 11 registered roster seed data.
///
/// Only AK (#33) has a confirmed full name (`Aravindkumar Sakthivel`).
/// Other players' full names are left empty so they are clearly marked
/// as requiring completion without inventing personal details.
/// Sree Hari (#27) has a pending mobile number (`null`).
abstract final class MockRosterData {
  static List<PlayerProfile> initialPlayers() => const [
        PlayerProfile(
          id: 'p_ak_33',
          userId: 'u_ak_33',
          fullName: 'Aravindkumar Sakthivel',
          jerseyName: 'AK',
          jerseyNumber: 33,
          primaryRole: 'All-Rounder',
          battingStyle: 'Right Handed',
          bowlingStyle: 'Right-arm Medium',
          battingPosition: 'No. 4',
          isActive: true,
          isSuperAdmin: true,
        ),
        PlayerProfile(
          id: 'p_navee_14',
          userId: 'u_navee_14',
          fullName: '',
          jerseyName: 'NAVEE',
          jerseyNumber: 14,
          primaryRole: 'Batter',
          battingStyle: 'Right Handed',
          bowlingStyle: 'Right-arm Offbreak',
          battingPosition: 'Opener',
          isActive: true,
        ),
        PlayerProfile(
          id: 'p_varshan_24',
          userId: 'u_varshan_24',
          fullName: '',
          jerseyName: 'VARSHAN',
          jerseyNumber: 24,
          primaryRole: 'All-Rounder',
          battingStyle: 'Right Handed',
          bowlingStyle: 'Right-arm Medium',
          battingPosition: 'No. 3',
          isActive: true,
        ),
        PlayerProfile(
          id: 'p_hari_01',
          userId: 'u_hari_01',
          fullName: '',
          jerseyName: 'HARI',
          jerseyNumber: 1,
          primaryRole: 'Wicketkeeper',
          battingStyle: 'Right Handed',
          bowlingStyle: 'None',
          battingPosition: 'Opener',
          isActive: true,
        ),
        PlayerProfile(
          id: 'p_rethick_11',
          userId: 'u_rethick_11',
          fullName: '',
          jerseyName: 'RETHICK',
          jerseyNumber: 11,
          primaryRole: 'Bowler',
          battingStyle: 'Right Handed',
          bowlingStyle: 'Right-arm Fast',
          battingPosition: 'Lower Order',
          isActive: true,
        ),
        PlayerProfile(
          id: 'p_sai_66',
          userId: 'u_sai_66',
          fullName: '',
          jerseyName: 'SAI',
          jerseyNumber: 66,
          primaryRole: 'Batter',
          battingStyle: 'Right Handed',
          bowlingStyle: 'Right-arm Medium',
          battingPosition: 'Middle Order',
          isActive: true,
        ),
        PlayerProfile(
          id: 'p_drew_49',
          userId: 'u_drew_49',
          fullName: '',
          jerseyName: 'DREW',
          jerseyNumber: 49,
          primaryRole: 'All-Rounder',
          battingStyle: 'Left Handed',
          bowlingStyle: 'Left-arm Orthodox',
          battingPosition: 'Middle Order',
          isActive: true,
        ),
        PlayerProfile(
          id: 'p_vijith_06',
          userId: 'u_vijith_06',
          fullName: '',
          jerseyName: 'VIJITH',
          jerseyNumber: 6,
          primaryRole: 'Bowler',
          battingStyle: 'Right Handed',
          bowlingStyle: 'Right-arm Medium',
          battingPosition: 'Lower Order',
          isActive: true,
        ),
        PlayerProfile(
          id: 'p_aadhavan_12',
          userId: 'u_aadhavan_12',
          fullName: '',
          jerseyName: 'AADHAVAN',
          jerseyNumber: 12,
          primaryRole: 'Batter',
          battingStyle: 'Right Handed',
          bowlingStyle: 'Right-arm Offbreak',
          battingPosition: 'Middle Order',
          isActive: true,
        ),
        PlayerProfile(
          id: 'p_naveen_ms_69',
          userId: 'u_naveen_ms_69',
          fullName: '',
          jerseyName: 'NAVEEN M S',
          jerseyNumber: 69,
          primaryRole: 'All-Rounder',
          battingStyle: 'Right Handed',
          bowlingStyle: 'Right-arm Legbreak',
          battingPosition: 'Middle Order',
          isActive: true,
        ),
        PlayerProfile(
          id: 'p_kanth_07',
          userId: 'u_kanth_07',
          fullName: '',
          jerseyName: 'KANTH',
          jerseyNumber: 7,
          primaryRole: 'Batter',
          battingStyle: 'Right Handed',
          bowlingStyle: 'Right-arm Medium',
          battingPosition: 'Finisher',
          isActive: true,
        ),
        PlayerProfile(
          id: 'p_hk_26',
          userId: 'u_hk_26',
          fullName: '',
          jerseyName: 'HK',
          jerseyNumber: 26,
          primaryRole: 'Bowler',
          battingStyle: 'Right Handed',
          bowlingStyle: 'Right-arm Fast',
          battingPosition: 'Lower Order',
          isActive: true,
        ),
        PlayerProfile(
          id: 'p_sree_hari_27',
          userId: 'u_sree_hari_27',
          fullName: '',
          jerseyName: 'SREE HARI',
          jerseyNumber: 27,
          primaryRole: 'All-Rounder',
          battingStyle: 'Right Handed',
          bowlingStyle: 'Right-arm Medium',
          battingPosition: 'Middle Order',
          isActive: true,
        ),
        PlayerProfile(
          id: 'p_gk_03',
          userId: 'u_gk_03',
          fullName: '',
          jerseyName: 'G K',
          jerseyNumber: 3,
          primaryRole: 'Bowler',
          battingStyle: 'Right Handed',
          bowlingStyle: 'Right-arm Offbreak',
          battingPosition: 'Lower Order',
          isActive: true,
        ),
      ];

  static Map<String, PrivatePlayerContact> initialPrivateContacts() => const {
        'p_ak_33': PrivatePlayerContact(phone: '7825096728'),
        'p_navee_14': PrivatePlayerContact(phone: '8072675913'),
        'p_varshan_24': PrivatePlayerContact(phone: '8248707612'),
        'p_hari_01': PrivatePlayerContact(phone: '8610629845'),
        'p_rethick_11': PrivatePlayerContact(phone: '9842296605'),
        'p_sai_66': PrivatePlayerContact(phone: '7904737647'),
        'p_drew_49': PrivatePlayerContact(phone: '9965146362'),
        'p_vijith_06': PrivatePlayerContact(phone: '9585858660'),
        'p_aadhavan_12': PrivatePlayerContact(phone: '9585321607'),
        'p_naveen_ms_69': PrivatePlayerContact(phone: '9600579754'),
        'p_kanth_07': PrivatePlayerContact(phone: '6374198707'),
        'p_hk_26': PrivatePlayerContact(phone: '6385279258'),
        // Sree Hari (#27): mobile number is pending — intentionally null.
        'p_sree_hari_27': PrivatePlayerContact(phone: null),
        'p_gk_03': PrivatePlayerContact(phone: '7904878487'),
      };

  /// Fresh season default: zero historical or pre-scheduled matches.
  static List<CricketMatch> initialMatches() => const [];

  /// Sample fixtures reserved exclusively for automated widget/unit tests.
  static List<CricketMatch> sampleMatchesForTesting() {
    final now = DateTime.now();
    return [
      CricketMatch(
        id: 'sample_match_upcoming',
        title: 'Sunday League Fixture (Sample)',
        opponent: 'Chennai Strikers XI',
        venue: 'YMCA Ground, Nandanam',
        matchDate: now.add(const Duration(days: 3, hours: 2)),
        format: MatchFormat.overs20,
        overs: 20,
        status: MatchStatus.upcoming,
        playingXiIds: const [
          'p_ak_33',
          'p_navee_14',
          'p_varshan_24',
          'p_hari_01',
          'p_rethick_11',
          'p_sai_66',
          'p_drew_49',
          'p_vijith_06',
          'p_aadhavan_12',
          'p_kanth_07',
          'p_hk_26',
        ],
        substituteIds: const ['p_naveen_ms_69', 'p_sree_hari_27', 'p_gk_03'],
        captainId: 'p_ak_33',
        wicketkeeperId: 'p_hari_01',
        isSampleData: true,
        createdBy: 'u_ak_33',
      ),
      CricketMatch(
        id: 'sample_match_live',
        title: 'Midweek T20 Clash (Sample)',
        opponent: 'Metro Kings CC',
        venue: 'Marina Turf Arena',
        matchDate: now.subtract(const Duration(hours: 1)),
        format: MatchFormat.overs20,
        overs: 20,
        status: MatchStatus.live,
        tossWinner: 'BEYOND 11',
        tossDecision: 'Bat First',
        playingXiIds: const [
          'p_ak_33',
          'p_navee_14',
          'p_varshan_24',
          'p_hari_01',
          'p_rethick_11',
          'p_sai_66',
          'p_drew_49',
          'p_vijith_06',
          'p_kanth_07',
          'p_hk_26',
          'p_gk_03',
        ],
        captainId: 'p_ak_33',
        wicketkeeperId: 'p_hari_01',
        isSampleData: true,
        createdBy: 'u_ak_33',
      ),
      CricketMatch(
        id: 'sample_match_completed',
        title: 'Season Opener (Sample)',
        opponent: 'Royal Titans',
        venue: 'SPIC Cricket Ground',
        matchDate: now.subtract(const Duration(days: 6)),
        format: MatchFormat.overs20,
        overs: 20,
        status: MatchStatus.completed,
        tossWinner: 'BEYOND 11',
        tossDecision: 'Bat First',
        resultSummary: 'BEYOND 11 won by 24 runs',
        winnerTeam: 'BEYOND 11',
        margin: '24 runs',
        playerOfTheMatchId: 'p_ak_33',
        playerOfTheMatchName: 'AK (#33)',
        playingXiIds: const [
          'p_ak_33',
          'p_navee_14',
          'p_varshan_24',
          'p_hari_01',
          'p_rethick_11',
          'p_sai_66',
          'p_drew_49',
          'p_vijith_06',
          'p_aadhavan_12',
          'p_kanth_07',
          'p_hk_26',
        ],
        captainId: 'p_ak_33',
        wicketkeeperId: 'p_hari_01',
        isSampleData: true,
        createdBy: 'u_ak_33',
      ),
    ];
  }

  /// Fresh season default: zero innings configs.
  static Map<String, List<InningsConfig>> initialInningsConfigs() => const {};

  /// Sample innings configs reserved exclusively for automated tests.
  static Map<String, List<InningsConfig>> sampleInningsConfigsForTesting() =>
      const {
        'sample_match_live': [
          InningsConfig(
            matchId: 'sample_match_live',
            inningsNumber: 1,
            battingTeamName: 'BEYOND 11',
            bowlingTeamName: 'Metro Kings CC',
            maxOvers: 20,
          ),
        ],
        'sample_match_completed': [
          InningsConfig(
            matchId: 'sample_match_completed',
            inningsNumber: 1,
            battingTeamName: 'BEYOND 11',
            bowlingTeamName: 'Royal Titans',
            maxOvers: 20,
          ),
          InningsConfig(
            matchId: 'sample_match_completed',
            inningsNumber: 2,
            battingTeamName: 'Royal Titans',
            bowlingTeamName: 'BEYOND 11',
            maxOvers: 20,
            target: 145,
          ),
        ],
      };

  /// Fresh season default: zero deliveries.
  static Map<String, List<DeliveryEvent>> initialDeliveries() => const {};

  /// Sample deliveries reserved exclusively for automated tests.
  static Map<String, List<DeliveryEvent>> sampleDeliveriesForTesting() {
    final now = DateTime.now();
    return {
      'sample_match_live': [
        DeliveryEvent(
          id: DeliveryEvent.buildId('sample_match_live', 1, 1),
          matchId: 'sample_match_live',
          inningsNumber: 1,
          sequenceNumber: 1,
          strikerId: 'p_hari_01',
          strikerName: 'HARI (#01)',
          nonStrikerId: 'p_navee_14',
          nonStrikerName: 'NAVEE (#14)',
          bowlerId: 'opp_b1',
          bowlerName: 'R. Kumar',
          runsOffBat: 4,
          createdAt: now.subtract(const Duration(minutes: 20)),
        ),
        DeliveryEvent(
          id: DeliveryEvent.buildId('sample_match_live', 1, 2),
          matchId: 'sample_match_live',
          inningsNumber: 1,
          sequenceNumber: 2,
          strikerId: 'p_hari_01',
          strikerName: 'HARI (#01)',
          nonStrikerId: 'p_navee_14',
          nonStrikerName: 'NAVEE (#14)',
          bowlerId: 'opp_b1',
          bowlerName: 'R. Kumar',
          runsOffBat: 1,
          createdAt: now.subtract(const Duration(minutes: 19)),
        ),
        DeliveryEvent(
          id: DeliveryEvent.buildId('sample_match_live', 1, 3),
          matchId: 'sample_match_live',
          inningsNumber: 1,
          sequenceNumber: 3,
          strikerId: 'p_navee_14',
          strikerName: 'NAVEE (#14)',
          nonStrikerId: 'p_hari_01',
          nonStrikerName: 'HARI (#01)',
          bowlerId: 'opp_b1',
          bowlerName: 'R. Kumar',
          runsOffBat: 6,
          createdAt: now.subtract(const Duration(minutes: 18)),
        ),
      ],
      'sample_match_completed': [
        // Sample Innings 1: BEYOND 11 batting
        DeliveryEvent(
          id: DeliveryEvent.buildId('sample_match_completed', 1, 1),
          matchId: 'sample_match_completed',
          inningsNumber: 1,
          sequenceNumber: 1,
          strikerId: 'p_navee_14',
          strikerName: 'NAVEE (#14)',
          nonStrikerId: 'p_hari_01',
          nonStrikerName: 'HARI (#01)',
          bowlerId: 'opp_rt1',
          bowlerName: 'S. Iyer',
          runsOffBat: 4,
          createdAt: now.subtract(const Duration(days: 6)),
        ),
        DeliveryEvent(
          id: DeliveryEvent.buildId('sample_match_completed', 1, 2),
          matchId: 'sample_match_completed',
          inningsNumber: 1,
          sequenceNumber: 2,
          strikerId: 'p_ak_33',
          strikerName: 'Aravindkumar Sakthivel',
          nonStrikerId: 'p_varshan_24',
          nonStrikerName: 'VARSHAN (#24)',
          bowlerId: 'opp_rt1',
          bowlerName: 'S. Iyer',
          runsOffBat: 6,
          createdAt: now.subtract(const Duration(days: 6)),
        ),
        DeliveryEvent(
          id: DeliveryEvent.buildId('sample_match_completed', 1, 3),
          matchId: 'sample_match_completed',
          inningsNumber: 1,
          sequenceNumber: 3,
          strikerId: 'p_ak_33',
          strikerName: 'Aravindkumar Sakthivel',
          nonStrikerId: 'p_varshan_24',
          nonStrikerName: 'VARSHAN (#24)',
          bowlerId: 'opp_rt1',
          bowlerName: 'S. Iyer',
          runsOffBat: 4,
          createdAt: now.subtract(const Duration(days: 6)),
        ),
        // Sample Innings 2: BEYOND 11 bowling
        DeliveryEvent(
          id: DeliveryEvent.buildId('sample_match_completed', 2, 1),
          matchId: 'sample_match_completed',
          inningsNumber: 2,
          sequenceNumber: 1,
          strikerId: 'opp_bat1',
          strikerName: 'V. Nair',
          nonStrikerId: 'opp_bat2',
          nonStrikerName: 'M. Raj',
          bowlerId: 'p_rethick_11',
          bowlerName: 'RETHICK (#11)',
          runsOffBat: 0,
          isWicket: true,
          dismissalType: DismissalType.caught,
          dismissedBatterId: 'opp_bat1',
          dismissedBatterName: 'V. Nair',
          fielderId: 'p_ak_33',
          fielderName: 'Aravindkumar Sakthivel',
          createdAt: now.subtract(const Duration(days: 6)),
        ),
        DeliveryEvent(
          id: DeliveryEvent.buildId('sample_match_completed', 2, 2),
          matchId: 'sample_match_completed',
          inningsNumber: 2,
          sequenceNumber: 2,
          strikerId: 'opp_bat2',
          strikerName: 'M. Raj',
          nonStrikerId: 'opp_bat3',
          nonStrikerName: 'K. Das',
          bowlerId: 'p_hk_26',
          bowlerName: 'HK (#26)',
          runsOffBat: 0,
          isWicket: true,
          dismissalType: DismissalType.bowled,
          dismissedBatterId: 'opp_bat2',
          dismissedBatterName: 'M. Raj',
          createdAt: now.subtract(const Duration(days: 6)),
        ),
      ],
    };
  }

  /// Fresh season default: zero old announcements.
  static List<Announcement> initialAnnouncements() => const [];

  /// Fresh season default: one welcome notification only.
  static List<AppNotification> initialNotifications() {
    return [
      AppNotification(
        id: 'notif_welcome_v1',
        recipientId: 'all',
        title: 'Welcome to BEYOND 11',
        body:
            'Welcome to BEYOND 11! Your team profile is ready. Get set for the new cricket season!',
        type: 'welcome',
        requestId: 'fresh_season_welcome_v1',
        isRead: false,
        createdAt: DateTime(2026, 12, 30),
      ),
    ];
  }

  static List<GalleryItem> initialGalleryItems() => const [];
}
