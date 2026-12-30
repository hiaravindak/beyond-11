import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/mock/mock_repositories.dart';
import '../../../core/storage/storage_url_service.dart';
import '../../auth/presentation/providers/auth_providers.dart';
import '../domain/performance_card_data.dart';

class ArchivedPerformanceCard {
  const ArchivedPerformanceCard({
    required this.id,
    required this.matchId,
    required this.playerId,
    required this.cardType,
    required this.statsSnapshot,
    this.imageUrl,
    this.createdAt,
  });

  final String id;
  final String matchId;
  final String playerId;
  final PerformanceCardType cardType;
  final Map<String, dynamic> statsSnapshot;
  final String? imageUrl;
  final DateTime? createdAt;

  factory ArchivedPerformanceCard.fromSupabase(Map<String, dynamic> row) {
    final typeName = row['card_type'] as String? ?? 'individual';
    final cardType = PerformanceCardType.values.firstWhere(
      (t) => t.name == typeName,
      orElse: () => PerformanceCardType.individual,
    );
    return ArchivedPerformanceCard(
      id: row['id'] as String? ?? '',
      matchId: row['match_id'] as String? ?? '',
      playerId: row['player_id'] as String? ?? '',
      cardType: cardType,
      statsSnapshot: Map<String, dynamic>.from(
        row['stats_snapshot'] as Map? ?? const {},
      ),
      imageUrl: row['image_url'] as String?,
      createdAt: row['created_at'] != null
          ? DateTime.tryParse(row['created_at'] as String)?.toLocal()
          : null,
    );
  }
}

abstract interface class PerformanceCardRepository {
  Stream<List<ArchivedPerformanceCard>> watchMatchCards(String matchId);
  Future<void> archiveCard({
    required PerformanceCardData card,
    required Uint8List pngBytes,
  });
}

class SupabasePerformanceCardRepository implements PerformanceCardRepository {
  SupabasePerformanceCardRepository({
    required this.client,
    required this.storage,
  });

  final SupabaseClient client;
  final StorageUrlService storage;

  @override
  Stream<List<ArchivedPerformanceCard>> watchMatchCards(String matchId) {
    return client
        .from('performance_cards')
        .stream(primaryKey: ['id'])
        .eq('match_id', matchId)
        .order('created_at', ascending: false)
        .map((rows) => rows.map(ArchivedPerformanceCard.fromSupabase).toList());
  }

  @override
  Future<void> archiveCard({
    required PerformanceCardData card,
    required Uint8List pngBytes,
  }) async {
    final imageRef = await storage.uploadBytes(
      bucket: StorageUrlService.bucketPerformanceCards,
      path: '${card.match.id}/${card.cardId}.png',
      bytes: pngBytes,
      contentType: 'image/png',
    );

    await client.from('performance_cards').upsert(
      {
        'id': card.cardId,
        'match_id': card.match.id,
        'player_id': card.player.id,
        'card_type': card.type.name,
        'stats_snapshot': {
          'playerName': card.player.fullName,
          'jerseyNumber': card.player.jerseyNumber,
          'runs': card.performance.runsScored,
          'balls': card.performance.ballsFaced,
          'fours': card.performance.fours,
          'sixes': card.performance.sixes,
          'wickets': card.performance.wicketsTaken,
          'runsConceded': card.performance.runsConceded,
          'catches': card.performance.catches,
        },
        'image_url': imageRef,
      },
      onConflict: 'id',
    );
  }
}

class UnconfiguredPerformanceCardRepository
    implements PerformanceCardRepository {
  @override
  Stream<List<ArchivedPerformanceCard>> watchMatchCards(String matchId) =>
      Stream.value(const []);

  @override
  Future<void> archiveCard({
    required PerformanceCardData card,
    required Uint8List pngBytes,
  }) async {
    throw StateError('Supabase is not configured.');
  }
}

final performanceCardRepositoryProvider =
    Provider<PerformanceCardRepository>((ref) {
  final isReady = ref.watch(supabaseReadyProvider);
  if (!isReady) {
    return MockPerformanceCardRepository(ref.watch(mockClubStoreProvider));
  }
  return SupabasePerformanceCardRepository(
    client: ref.watch(supabaseClientProvider),
    storage: ref.watch(storageUrlServiceProvider),
  );
});

final archivedMatchCardsProvider =
    StreamProvider.family<List<ArchivedPerformanceCard>, String>(
  (ref, matchId) {
    return ref.watch(performanceCardRepositoryProvider).watchMatchCards(matchId);
  },
);
