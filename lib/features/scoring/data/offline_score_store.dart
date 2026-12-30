import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/delivery_event.dart';

/// Local persistence for ball-by-ball scoring events and offline sync queues.
///
/// Ensures Admin AK can score seamlessly without internet and synchronize
/// safely without duplicate deliveries when connectivity returns.
class OfflineScoreStore {
  OfflineScoreStore(this._prefs);

  final SharedPreferences _prefs;

  static String _eventsKey(String matchId) => 'b11_events_$matchId';
  static String _upsertsKey(String matchId) => 'b11_pending_upserts_$matchId';
  static String _deletesKey(String matchId) => 'b11_pending_deletes_$matchId';

  List<DeliveryEvent> loadEvents(String matchId) {
    final raw = _prefs.getString(_eventsKey(matchId));
    if (raw == null || raw.isEmpty) return const [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => DeliveryEvent.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList()
      ..sort((a, b) => a.sequenceNumber.compareTo(b.sequenceNumber));
  }

  Future<void> saveEvents(String matchId, List<DeliveryEvent> events) async {
    final encoded = jsonEncode(events.map((e) => e.toJson()).toList());
    await _prefs.setString(_eventsKey(matchId), encoded);
  }

  Set<String> getPendingUpserts(String matchId) {
    return (_prefs.getStringList(_upsertsKey(matchId)) ?? const []).toSet();
  }

  Set<String> getPendingDeletes(String matchId) {
    return (_prefs.getStringList(_deletesKey(matchId)) ?? const []).toSet();
  }

  Future<void> enqueueUpsert(String matchId, String deliveryId) async {
    final deletes = getPendingDeletes(matchId)..remove(deliveryId);
    final upserts = getPendingUpserts(matchId)..add(deliveryId);
    await _prefs.setStringList(_deletesKey(matchId), deletes.toList());
    await _prefs.setStringList(_upsertsKey(matchId), upserts.toList());
  }

  Future<void> enqueueDelete(String matchId, String deliveryId) async {
    final upserts = getPendingUpserts(matchId)..remove(deliveryId);
    final deletes = getPendingDeletes(matchId)..add(deliveryId);
    await _prefs.setStringList(_upsertsKey(matchId), upserts.toList());
    await _prefs.setStringList(_deletesKey(matchId), deletes.toList());
  }

  Future<void> clearSynced(
    String matchId, {
    required Set<String> syncedUpserts,
    required Set<String> syncedDeletes,
  }) async {
    final upserts = getPendingUpserts(matchId)..removeAll(syncedUpserts);
    final deletes = getPendingDeletes(matchId)..removeAll(syncedDeletes);
    await _prefs.setStringList(_upsertsKey(matchId), upserts.toList());
    await _prefs.setStringList(_deletesKey(matchId), deletes.toList());
  }

  int pendingCount(String matchId) =>
      getPendingUpserts(matchId).length + getPendingDeletes(matchId).length;

  static const String _freshSeasonResetKey = 'b11_fresh_season_reset_v1';

  /// One-time cleanup of stale offline match deliveries from previous seasons.
  Future<void> clearAllMatchCachesOnce() async {
    if (_prefs.getBool(_freshSeasonResetKey) == true) return;
    final staleKeys = _prefs.getKeys().where(
          (k) =>
              k.startsWith('b11_events_') ||
              k.startsWith('b11_pending_upserts_') ||
              k.startsWith('b11_pending_deletes_'),
        );
    for (final key in staleKeys.toList()) {
      await _prefs.remove(key);
    }
    await _prefs.setBool(_freshSeasonResetKey, true);
  }

  /// Conflict-safe merge of remote Firestore events with local pending changes.
  List<DeliveryEvent> mergeWithRemote({
    required String matchId,
    required List<DeliveryEvent> remoteEvents,
  }) {
    final localEvents = loadEvents(matchId);
    final pendingUpserts = getPendingUpserts(matchId);
    final pendingDeletes = getPendingDeletes(matchId);

    final byId = <String, DeliveryEvent>{};
    for (final r in remoteEvents) {
      if (!pendingDeletes.contains(r.id)) {
        byId[r.id] = r;
      }
    }
    for (final l in localEvents) {
      if (pendingUpserts.contains(l.id) && !pendingDeletes.contains(l.id)) {
        byId[l.id] = l;
      }
    }

    final merged = byId.values.toList()
      ..sort((a, b) => a.sequenceNumber.compareTo(b.sequenceNumber));
    return merged;
  }
}
