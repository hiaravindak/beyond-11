import 'package:beyond_11/core/storage/storage_url_service.dart';
import 'package:beyond_11/features/gallery/domain/gallery_item.dart';
import 'package:beyond_11/features/matches/domain/cricket_match.dart';
import 'package:beyond_11/features/players/domain/player_profile.dart';
import 'package:beyond_11/features/scoring/domain/delivery_event.dart';
import 'package:beyond_11/features/statistics/domain/statistics_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('StorageUrlService refs', () {
    test('buildRef and parseRef handle private bucket refs and http urls', () {
      final ref = StorageUrlService.buildRef(
        StorageUrlService.bucketPlayerAvatars,
        'player-1/avatar.jpg',
      );
      expect(ref, 'player-avatars:player-1/avatar.jpg');

      final parsed = StorageUrlService.parseRef(ref);
      expect(parsed?.bucket, 'player-avatars');
      expect(parsed?.path, 'player-1/avatar.jpg');

      expect(StorageUrlService.parseRef('https://example.com/a.jpg'), isNull);
      expect(StorageUrlService.parseRef('unknown-bucket:a.jpg'), isNull);
    });
  });

  group('Supabase model serialization', () {
    test('PlayerProfile.fromSupabase maps snake_case columns', () {
      final player = PlayerProfile.fromSupabase({
        'id': 'p-uuid-1',
        'user_id': 'u-uuid-1',
        'authorized_email': 'ak@beyond11.com',
        'full_name': 'AK',
        'jersey_name': 'AK',
        'jersey_number': 33,
        'primary_role': 'All-Rounder',
        'batting_style': 'Right Handed',
        'bowling_style': 'Right-arm Medium',
        'batting_position': 'No. 4',
        'is_active': true,
        'total_matches': 10,
        'total_runs': 420,
        'highest_score': 88,
        'batting_average': 52.5,
        'strike_rate': 145.0,
        'total_wickets': 12,
        'bowling_average': 18.2,
        'economy_rate': 6.4,
        'best_bowling': '3/21',
        'total_catches': 7,
      });

      expect(player.id, 'p-uuid-1');
      expect(player.userId, 'u-uuid-1');
      expect(player.authorizedEmail, 'ak@beyond11.com');
      expect(player.jerseyNumber, 33);
      expect(player.isOwnedBy('u-uuid-1'), isTrue);
      expect(player.isOwnedBy('other'), isFalse);
    });

    test('DeliveryEvent round-trips toSupabase and fromSupabase with fielderId',
        () {
      final event = DeliveryEvent(
        id: 'm1_inn1_seq1',
        matchId: 'm1',
        inningsNumber: 1,
        sequenceNumber: 1,
        strikerId: 'p1',
        strikerName: 'AK',
        nonStrikerId: 'p2',
        nonStrikerName: 'Rohit',
        bowlerId: 'opp-1',
        bowlerName: 'Opp Bowler',
        runsOffBat: 0,
        extraType: ExtraType.none,
        extraRuns: 0,
        isWicket: true,
        dismissalType: DismissalType.caught,
        dismissedBatterId: 'p1',
        dismissedBatterName: 'AK',
        fielderId: 'p3',
        fielderName: 'Virat',
        createdAt: DateTime.utc(2026, 12, 29, 10, 0),
      );

      final row = event.toSupabase();
      expect(row['fielder_id'], 'p3');
      expect(row['fielder_name'], 'Virat');

      final parsed = DeliveryEvent.fromSupabase(row);
      expect(parsed.fielderId, 'p3');
      expect(parsed.fielderName, 'Virat');
      expect(parsed.dismissalType, DismissalType.caught);
    });

    test('GalleryItem.fromSupabase maps media types', () {
      final item = GalleryItem.fromSupabase({
        'id': 'g1',
        'title': 'Final Six',
        'media_type': 'highlight',
        'media_url': 'gallery:highlights/final_six.mp4',
        'uploaded_by': 'u1',
      });
      expect(item.mediaType, GalleryMediaType.highlight);
      expect(item.mediaUrl, 'gallery:highlights/final_six.mp4');
    });
  });

  group('StatisticsEngine fielderId attribution', () {
    test('attributes catches by fielderId even if display name differs', () {
      const p1 = PlayerProfile(
        id: 'p1',
        fullName: 'Player One',
        jerseyName: 'P1',
        jerseyNumber: 1,
        primaryRole: 'Batter',
        battingStyle: 'Right Handed',
        bowlingStyle: 'None',
        battingPosition: 'Opener',
      );
      const p2 = PlayerProfile(
        id: 'p2',
        fullName: 'Player Two',
        jerseyName: 'P2',
        jerseyNumber: 2,
        primaryRole: 'Bowler',
        battingStyle: 'Right Handed',
        bowlingStyle: 'Fast',
        battingPosition: 'No. 8',
      );
      final match = CricketMatch(
        id: 'm1',
        title: 'Match 1',
        opponent: 'Rivals',
        venue: 'Ground',
        matchDate: DateTime(2026, 12, 1),
        format: MatchFormat.overs20,
        overs: 20,
        status: MatchStatus.completed,
      );
      final deliveries = [
        DeliveryEvent(
          id: 'm1_inn1_seq1',
          matchId: 'm1',
          inningsNumber: 1,
          sequenceNumber: 1,
          strikerId: 'opp1',
          strikerName: 'Opp Batter',
          nonStrikerId: 'opp2',
          nonStrikerName: 'Opp Runner',
          bowlerId: 'p2',
          bowlerName: 'Player Two',
          isWicket: true,
          dismissalType: DismissalType.caught,
          dismissedBatterId: 'opp1',
          dismissedBatterName: 'Opp Batter',
          fielderId: 'p1',
          fielderName: 'Different Nickname',
          createdAt: DateTime(2026, 12, 1),
        ),
      ];

      final stats = StatisticsEngine.computeCareerStatsForSquad(
        squad: const [p1, p2],
        matches: [match],
        deliveriesByMatch: {'m1': deliveries},
      );
      final p1Stats = stats.firstWhere((s) => s.player.id == 'p1');
      expect(p1Stats.catches, 1);
    });
  });
}
