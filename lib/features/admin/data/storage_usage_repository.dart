import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/mock/mock_club_store.dart';
import '../../../core/mock/mock_repositories.dart';
import '../../../core/storage/storage_url_service.dart';
import '../../auth/presentation/providers/auth_providers.dart';

class StorageUsageException implements Exception {
  const StorageUsageException(this.message);
  final String message;

  @override
  String toString() => message;
}

class BucketStorageUsage {
  const BucketStorageUsage({
    required this.bucketId,
    required this.fileCount,
    required this.totalBytes,
  });

  final String bucketId;
  final int fileCount;
  final int totalBytes;
}

class CloudStorageUsageReport {
  const CloudStorageUsageReport({
    required this.buckets,
    required this.totalBytes,
    required this.totalFiles,
    required this.fetchedAt,
    this.quotaBytes,
    this.quotaNote,
  });

  final List<BucketStorageUsage> buckets;
  final int totalBytes;
  final int totalFiles;
  final DateTime fetchedAt;
  final int? quotaBytes;
  final String? quotaNote;

  double? get usagePercentage {
    if (quotaBytes == null || quotaBytes! <= 0) return null;
    return (totalBytes / quotaBytes!) * 100.0;
  }
}

/// Formats byte counts into human-readable KB / MB / GB strings.
String formatStorageBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
  final mb = kb / 1024;
  if (mb < 1024) return '${mb.toStringAsFixed(2)} MB';
  final gb = mb / 1024;
  return '${gb.toStringAsFixed(2)} GB';
}

abstract interface class StorageUsageRepository {
  static const List<String> officialBuckets = [
    StorageUrlService.bucketPlayerAvatars,
    StorageUrlService.bucketProfileRequests,
    StorageUrlService.bucketAnnouncements,
    StorageUrlService.bucketPerformanceCards,
    StorageUrlService.bucketGallery,
  ];

  Future<CloudStorageUsageReport> fetchUsage({required bool isSuperAdmin});
}

class SupabaseStorageUsageRepository implements StorageUsageRepository {
  SupabaseStorageUsageRepository({required this.client});

  final SupabaseClient client;

  @override
  Future<CloudStorageUsageReport> fetchUsage({
    required bool isSuperAdmin,
  }) async {
    if (!isSuperAdmin) {
      throw const StorageUsageException(
        'Access denied. Only Super Admin AK can view cloud storage usage.',
      );
    }

    // Prefer a protected server-side read-only RPC when deployed.
    try {
      final rpcResult = await client.rpc('get_storage_usage_summary');
      if (rpcResult is List) {
        final byBucket = <String, BucketStorageUsage>{};
        for (final row in rpcResult) {
          if (row is Map) {
            final id = row['bucket_id'] as String? ?? '';
            final count = (row['file_count'] as num?)?.toInt() ?? 0;
            final bytes = (row['total_bytes'] as num?)?.toInt() ?? 0;
            if (id.isNotEmpty) {
              byBucket[id] = BucketStorageUsage(
                bucketId: id,
                fileCount: count,
                totalBytes: bytes,
              );
            }
          }
        }
        final ordered = StorageUsageRepository.officialBuckets
            .map(
              (b) =>
                  byBucket[b] ??
                  BucketStorageUsage(bucketId: b, fileCount: 0, totalBytes: 0),
            )
            .toList();
        return CloudStorageUsageReport(
          buckets: ordered,
          totalBytes: ordered.fold(0, (sum, b) => sum + b.totalBytes),
          totalFiles: ordered.fold(0, (sum, b) => sum + b.fileCount),
          fetchedAt: DateTime.now(),
          quotaBytes: null,
          quotaNote:
              'Supabase plan quota is not exposed via client RPC; showing actual stored object usage.',
        );
      }
    } on PostgrestException {
      // RPC not deployed; fall through to RLS-protected bucket metadata listing.
    }

    try {
      final usages = <BucketStorageUsage>[];
      for (final bucket in StorageUsageRepository.officialBuckets) {
        final agg = await _aggregateBucket(bucket, '');
        usages.add(
          BucketStorageUsage(
            bucketId: bucket,
            fileCount: agg.count,
            totalBytes: agg.bytes,
          ),
        );
      }

      return CloudStorageUsageReport(
        buckets: usages,
        totalBytes: usages.fold(0, (sum, b) => sum + b.totalBytes),
        totalFiles: usages.fold(0, (sum, b) => sum + b.fileCount),
        fetchedAt: DateTime.now(),
        quotaBytes: null,
        quotaNote:
            'Supabase plan quota is unavailable from the client SDK; showing actual stored object metadata.',
      );
    } catch (e) {
      throw StorageUsageException('Unable to load cloud storage usage: $e');
    }
  }

  Future<({int count, int bytes})> _aggregateBucket(
    String bucket,
    String path,
  ) async {
    final objects = await client.storage.from(bucket).list(path: path);
    var count = 0;
    var bytes = 0;
    for (final obj in objects) {
      final size = (obj.metadata?['size'] as num?)?.toInt();
      if (size != null) {
        count += 1;
        bytes += size;
      } else if (obj.id == null && obj.name.isNotEmpty) {
        final childPath = path.isEmpty ? obj.name : '$path/${obj.name}';
        final sub = await _aggregateBucket(bucket, childPath);
        count += sub.count;
        bytes += sub.bytes;
      }
    }
    return (count: count, bytes: bytes);
  }
}

class MockStorageUsageRepository implements StorageUsageRepository {
  MockStorageUsageRepository(this._store);
  final MockClubStore _store;

  @override
  Future<CloudStorageUsageReport> fetchUsage({
    required bool isSuperAdmin,
  }) async {
    if (!isSuperAdmin) {
      throw const StorageUsageException(
        'Access denied. Only Super Admin AK can view cloud storage usage.',
      );
    }
    final gallery = await _store.watchGalleryItems().first;
    final players = await _store.watchPlayers().first;
    final avatarCount =
        players.where((p) => (p.photoUrl ?? '').isNotEmpty).length;

    final buckets = [
      BucketStorageUsage(
        bucketId: StorageUrlService.bucketPlayerAvatars,
        fileCount: avatarCount,
        totalBytes: avatarCount * 245760,
      ),
      const BucketStorageUsage(
        bucketId: StorageUrlService.bucketProfileRequests,
        fileCount: 0,
        totalBytes: 0,
      ),
      const BucketStorageUsage(
        bucketId: StorageUrlService.bucketAnnouncements,
        fileCount: 0,
        totalBytes: 0,
      ),
      const BucketStorageUsage(
        bucketId: StorageUrlService.bucketPerformanceCards,
        fileCount: 0,
        totalBytes: 0,
      ),
      BucketStorageUsage(
        bucketId: StorageUrlService.bucketGallery,
        fileCount: gallery.length,
        totalBytes: gallery.length * 1048576,
      ),
    ];

    return CloudStorageUsageReport(
      buckets: buckets,
      totalBytes: buckets.fold(0, (sum, b) => sum + b.totalBytes),
      totalFiles: buckets.fold(0, (sum, b) => sum + b.fileCount),
      fetchedAt: DateTime.now(),
      quotaBytes: null,
      quotaNote:
          'Plan quota is unavailable in local/mock mode; showing simulated bucket totals.',
    );
  }
}

final storageUsageRepositoryProvider = Provider<StorageUsageRepository>((ref) {
  final isReady = ref.watch(supabaseReadyProvider);
  if (!isReady) {
    return MockStorageUsageRepository(ref.watch(mockClubStoreProvider));
  }
  return SupabaseStorageUsageRepository(client: ref.watch(supabaseClientProvider));
});

final cloudStorageUsageProvider =
    FutureProvider.autoDispose<CloudStorageUsageReport>((ref) {
  final isAdmin = ref.watch(isSuperAdminProvider);
  return ref
      .watch(storageUsageRepositoryProvider)
      .fetchUsage(isSuperAdmin: isAdmin);
});
