import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/mock/mock_repositories.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../matches/domain/cricket_match.dart';
import '../../data/offline_score_store.dart';
import '../../data/scoring_repository.dart';
import '../../data/supabase_scoring_repository.dart';
import '../../domain/delivery_event.dart';

final sharedPreferencesProvider = FutureProvider<SharedPreferences>((ref) {
  return SharedPreferences.getInstance();
});

final offlineScoreStoreProvider = Provider<OfflineScoreStore?>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider).value;
  if (prefs == null) return null;
  final store = OfflineScoreStore(prefs);
  store.clearAllMatchCachesOnce();
  return store;
});

final scoringRepositoryProvider = Provider<ScoringRepository>((ref) {
  final isReady = ref.watch(supabaseReadyProvider);
  if (!isReady) return MockScoringRepository(ref.watch(mockClubStoreProvider));
  return SupabaseScoringRepository(client: ref.watch(supabaseClientProvider));
});

final inningsConfigsProvider =
    StreamProvider.family<List<InningsConfig>, String>((ref, matchId) {
  return ref.watch(scoringRepositoryProvider).watchInningsConfigs(matchId);
});

final remoteDeliveriesProvider =
    StreamProvider.family<List<DeliveryEvent>, String>((ref, matchId) {
  return ref.watch(scoringRepositoryProvider).watchDeliveries(matchId);
});

class MatchScoringState {
  const MatchScoringState({
    required this.events,
    this.pendingSyncCount = 0,
    this.isSyncing = false,
    this.syncError,
  });

  final List<DeliveryEvent> events;
  final int pendingSyncCount;
  final bool isSyncing;
  final String? syncError;

  MatchScoringState copyWith({
    List<DeliveryEvent>? events,
    int? pendingSyncCount,
    bool? isSyncing,
    String? syncError,
  }) {
    return MatchScoringState(
      events: events ?? this.events,
      pendingSyncCount: pendingSyncCount ?? this.pendingSyncCount,
      isSyncing: isSyncing ?? this.isSyncing,
      syncError: syncError,
    );
  }
}

class MatchScoringNotifier extends Notifier<MatchScoringState> {
  MatchScoringNotifier(this.matchId);
  final String matchId;

  @override
  MatchScoringState build() {
    final store = ref.watch(offlineScoreStoreProvider);
    final remote = ref.watch(remoteDeliveriesProvider(matchId)).value ?? const [];

    if (store == null) {
      return MatchScoringState(events: remote);
    }

    final merged = store.mergeWithRemote(
      matchId: matchId,
      remoteEvents: remote,
    );
    return MatchScoringState(
      events: merged,
      pendingSyncCount: store.pendingCount(matchId),
    );
  }

  Future<void> recordDelivery(DeliveryEvent event) async {
    final store = ref.read(offlineScoreStoreProvider);
    final updated = [...state.events, event]
      ..sort((a, b) => a.sequenceNumber.compareTo(b.sequenceNumber));

    if (store != null) {
      await store.saveEvents(matchId, updated);
      await store.enqueueUpsert(matchId, event.id);
    }

    state = state.copyWith(
      events: updated,
      pendingSyncCount: store?.pendingCount(matchId) ?? 0,
      syncError: null,
    );

    await syncNow();
  }

  Future<void> undoLastDelivery(int inningsNumber) async {
    final inningsEvents = state.events
        .where((e) => e.inningsNumber == inningsNumber)
        .toList()
      ..sort((a, b) => a.sequenceNumber.compareTo(b.sequenceNumber));
    if (inningsEvents.isEmpty) return;

    final last = inningsEvents.last;
    final store = ref.read(offlineScoreStoreProvider);
    final updated = state.events.where((e) => e.id != last.id).toList();

    if (store != null) {
      await store.saveEvents(matchId, updated);
      await store.enqueueDelete(matchId, last.id);
    }

    state = state.copyWith(
      events: updated,
      pendingSyncCount: store?.pendingCount(matchId) ?? 0,
      syncError: null,
    );

    await syncNow();
  }

  Future<void> correctDelivery(DeliveryEvent corrected) async {
    final store = ref.read(offlineScoreStoreProvider);
    final updated = state.events
        .map((e) => e.id == corrected.id ? corrected : e)
        .toList()
      ..sort((a, b) => a.sequenceNumber.compareTo(b.sequenceNumber));

    if (store != null) {
      await store.saveEvents(matchId, updated);
      await store.enqueueUpsert(matchId, corrected.id);
    }

    state = state.copyWith(
      events: updated,
      pendingSyncCount: store?.pendingCount(matchId) ?? 0,
      syncError: null,
    );

    await syncNow();
  }

  Future<void> syncNow() async {
    final store = ref.read(offlineScoreStoreProvider);
    if (store == null) return;

    final upsertIds = store.getPendingUpserts(matchId);
    final deleteIds = store.getPendingDeletes(matchId);
    if (upsertIds.isEmpty && deleteIds.isEmpty) return;

    state = state.copyWith(isSyncing: true, syncError: null);
    try {
      final upsertEvents =
          state.events.where((e) => upsertIds.contains(e.id)).toList();

      await ref.read(scoringRepositoryProvider).syncPendingDeliveries(
            matchId: matchId,
            upsertEvents: upsertEvents,
            deleteIds: deleteIds,
          );

      await store.clearSynced(
        matchId,
        syncedUpserts: upsertIds,
        syncedDeletes: deleteIds,
      );

      state = state.copyWith(
        isSyncing: false,
        pendingSyncCount: store.pendingCount(matchId),
        syncError: null,
      );
    } catch (_) {
      state = state.copyWith(
        isSyncing: false,
        pendingSyncCount: store.pendingCount(matchId),
        syncError: 'Offline — queued locally for sync',
      );
    }
  }

  Future<void> startInnings(InningsConfig config, {String? tossWinner, String? tossDecision}) async {
    final repo = ref.read(scoringRepositoryProvider);
    await repo.saveInningsConfig(config);
    await repo.setMatchStatus(
      matchId: matchId,
      status: MatchStatus.live,
      tossWinner: tossWinner,
      tossDecision: tossDecision,
    );
  }

  Future<void> publishResult({
    required String resultSummary,
    required String winnerTeam,
    required String margin,
    required String playerOfTheMatchId,
    required String playerOfTheMatchName,
  }) {
    return ref.read(scoringRepositoryProvider).publishMatchResult(
          matchId: matchId,
          resultSummary: resultSummary,
          winnerTeam: winnerTeam,
          margin: margin,
          playerOfTheMatchId: playerOfTheMatchId,
          playerOfTheMatchName: playerOfTheMatchName,
        );
  }
}

final matchScoringProvider =
    NotifierProvider.family<MatchScoringNotifier, MatchScoringState, String>(
  MatchScoringNotifier.new,
);
