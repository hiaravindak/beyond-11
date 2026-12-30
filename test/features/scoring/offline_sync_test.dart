import 'package:beyond_11/features/scoring/data/offline_score_store.dart';
import 'package:beyond_11/features/scoring/domain/delivery_event.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('OfflineScoreStore', () {
    late OfflineScoreStore store;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      store = OfflineScoreStore(prefs);
    });

    test('persists local deliveries and merges with remote without duplicates',
        () async {
      final ball1 = DeliveryEvent(
        id: DeliveryEvent.buildId('m1', 1, 1),
        matchId: 'm1',
        inningsNumber: 1,
        sequenceNumber: 1,
        strikerId: 'p1',
        strikerName: 'AK',
        nonStrikerId: 'p2',
        nonStrikerName: 'Rohit',
        bowlerId: 'b1',
        bowlerName: 'Starc',
        runsOffBat: 4,
        createdAt: DateTime(2026, 12, 29),
      );
      final ball2Offline = DeliveryEvent(
        id: DeliveryEvent.buildId('m1', 1, 2),
        matchId: 'm1',
        inningsNumber: 1,
        sequenceNumber: 2,
        strikerId: 'p1',
        strikerName: 'AK',
        nonStrikerId: 'p2',
        nonStrikerName: 'Rohit',
        bowlerId: 'b1',
        bowlerName: 'Starc',
        runsOffBat: 6,
        createdAt: DateTime(2026, 12, 29),
      );

      await store.saveEvents('m1', [ball1, ball2Offline]);
      await store.enqueueUpsert('m1', ball2Offline.id);

      expect(store.pendingCount('m1'), 1);

      // Remote already has ball1 (and even if remote also had ball2, merge deduplicates by ID)
      final merged = store.mergeWithRemote(
        matchId: 'm1',
        remoteEvents: [ball1],
      );
      expect(merged.length, 2);
      expect(merged.map((e) => e.id), [ball1.id, ball2Offline.id]);

      await store.clearSynced(
        'm1',
        syncedUpserts: {ball2Offline.id},
        syncedDeletes: const {},
      );
      expect(store.pendingCount('m1'), 0);
    });

    test('respects pending offline undo/delete during remote merge', () async {
      final ball1 = DeliveryEvent(
        id: DeliveryEvent.buildId('m1', 1, 1),
        matchId: 'm1',
        inningsNumber: 1,
        sequenceNumber: 1,
        strikerId: 'p1',
        strikerName: 'AK',
        nonStrikerId: 'p2',
        nonStrikerName: 'Rohit',
        bowlerId: 'b1',
        bowlerName: 'Starc',
        runsOffBat: 1,
        createdAt: DateTime(2026, 12, 29),
      );

      await store.enqueueDelete('m1', ball1.id);
      final merged = store.mergeWithRemote(
        matchId: 'm1',
        remoteEvents: [ball1],
      );

      expect(merged, isEmpty);
    });
  });
}
