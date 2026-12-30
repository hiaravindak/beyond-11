import 'package:beyond_11/core/mock/mock_club_store.dart';
import 'package:beyond_11/features/scoring/data/offline_score_store.dart';
import 'package:beyond_11/features/statistics/domain/statistics_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Fresh Season Reset', () {
    test(
        'MockClubStore starts with 0 matches, 0 announcements, 14 preserved players, zeroed stats, and 1 welcome notification',
        () async {
      final store = MockClubStore();

      final players = await store.watchPlayers().first;
      expect(players.length, 14);
      final ak = players.firstWhere((p) => p.jerseyNumber == 33);
      expect(ak.jerseyName, 'AK');
      expect(ak.fullName, 'Aravindkumar Sakthivel');
      expect(ak.isSuperAdmin, isTrue);

      for (final p in players) {
        expect(p.totalMatches, 0);
        expect(p.totalRuns, 0);
        expect(p.highestScore, 0);
        expect(p.battingAverage, 0.0);
        expect(p.strikeRate, 0.0);
        expect(p.totalWickets, 0);
        expect(p.bowlingAverage, 0.0);
        expect(p.economyRate, 0.0);
        expect(p.bestBowling, '-');
        expect(p.totalCatches, 0);
      }

      final matches = await store.watchMatches().first;
      expect(matches, isEmpty);

      final announcements = await store.watchAnnouncements().first;
      expect(announcements, isEmpty);

      final notifications = await store.watchUserNotifications('u_ak_33').first;
      expect(notifications.length, 1);
      expect(
        notifications.first.body,
        'Welcome to BEYOND 11! Your team profile is ready. Get set for the new cricket season!',
      );
      expect(notifications.first.type, 'welcome');

      // StatisticsEngine computes clean zeroed stats for all 14 players
      final careerStats = StatisticsEngine.computeCareerStatsForSquad(
        squad: players,
        matches: matches,
        deliveriesByMatch: const {},
      );
      expect(careerStats.length, 14);
      for (final s in careerStats) {
        expect(s.matchesPlayed, 0);
        expect(s.inningsBatted, 0);
        expect(s.totalRuns, 0);
        expect(s.totalWickets, 0);
        expect(s.battingAverage, 0.0);
        expect(s.strikeRate, 0.0);
        expect(s.economyRate, 0.0);
        expect(s.fours, 0);
        expect(s.sixes, 0);
      }
    });

    test('OfflineScoreStore.clearAllMatchCachesOnce clears stale delivery keys once',
        () async {
      SharedPreferences.setMockInitialValues({
        'b11_events_old_match': '[{"id":"old"}]',
        'b11_pending_upserts_old_match': ['old'],
        'b11_pending_deletes_old_match': ['del'],
        'unrelated_user_pref': 'keep_me',
      });
      final prefs = await SharedPreferences.getInstance();
      final offlineStore = OfflineScoreStore(prefs);

      await offlineStore.clearAllMatchCachesOnce();

      expect(prefs.getString('b11_events_old_match'), isNull);
      expect(prefs.getStringList('b11_pending_upserts_old_match'), isNull);
      expect(prefs.getStringList('b11_pending_deletes_old_match'), isNull);
      expect(prefs.getString('unrelated_user_pref'), 'keep_me');
      expect(prefs.getBool('b11_fresh_season_reset_v1'), isTrue);
    });
  });
}
