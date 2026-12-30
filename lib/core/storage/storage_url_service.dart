import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show NetworkImage, PaintingBinding;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/presentation/providers/auth_providers.dart';

class StoragePromotionException implements Exception {
  const StoragePromotionException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Manages private Supabase Storage uploads and cached signed URL resolution.
///
/// All five BEYOND 11 buckets are private (`public = false`):
/// - `player-avatars`
/// - `profile-requests`
/// - `announcements`
/// - `performance-cards`
/// - `gallery`
///
/// Database columns store canonical references formatted as `<bucket>:<path>`
/// rather than public URLs.
class StorageUrlService {
  StorageUrlService(this._client);

  final SupabaseClient _client;

  static const bucketPlayerAvatars = 'player-avatars';
  static const bucketProfileRequests = 'profile-requests';
  static const bucketAnnouncements = 'announcements';
  static const bucketPerformanceCards = 'performance-cards';
  static const bucketGallery = 'gallery';

  static const _knownBuckets = <String>{
    bucketPlayerAvatars,
    bucketProfileRequests,
    bucketAnnouncements,
    bucketPerformanceCards,
    bucketGallery,
  };

  final Map<String, _CachedSignedUrl> _cache = {};

  static String buildRef(String bucket, String path) => '$bucket:$path';

  static ({String bucket, String path})? parseRef(String? ref) {
    if (ref == null || ref.isEmpty) return null;
    if (ref.startsWith('http://') || ref.startsWith('https://')) return null;

    final colonIndex = ref.indexOf(':');
    if (colonIndex <= 0) return null;

    final bucket = ref.substring(0, colonIndex);
    final path = ref.substring(colonIndex + 1);
    if (!_knownBuckets.contains(bucket) || path.isEmpty) return null;
    return (bucket: bucket, path: path);
  }

  Future<String> uploadBytes({
    required String bucket,
    required String path,
    required Uint8List bytes,
    String? contentType,
    bool upsert = true,
  }) async {
    await _client.storage.from(bucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            contentType: contentType ?? 'image/jpeg',
            upsert: upsert,
          ),
        );
    final ref = buildRef(bucket, path);
    _cache.remove(ref);
    return ref;
  }

  /// Uploads a player's staged profile photo under `profile-requests/{authUid}/`.
  Future<String> uploadProfileRequestPhoto({
    required String authUid,
    required String fileName,
    required Uint8List bytes,
    String? contentType,
  }) {
    final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final path = '$authUid/${DateTime.now().millisecondsSinceEpoch}_$safeName';
    return uploadBytes(
      bucket: bucketProfileRequests,
      path: path,
      bytes: bytes,
      contentType: contentType ?? 'image/jpeg',
    );
  }

  /// Copies an approved staged photo from `profile-requests` into
  /// `player-avatars/{playerId}/` so all active team members can read it.
  Future<String> promoteProfilePhotoToAvatar({
    required String sourceRef,
    required String playerId,
  }) async {
    final parsed = parseRef(sourceRef);
    if (parsed == null) {
      throw const StoragePromotionException('Invalid staged photo reference.');
    }
    if (parsed.bucket == bucketPlayerAvatars) return sourceRef;

    try {
      final bytes =
          await _client.storage.from(parsed.bucket).download(parsed.path);
      if (bytes.isEmpty) {
        throw const StoragePromotionException('Staged photo file is empty.');
      }
      final ext = parsed.path.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
      final destPath =
          '$playerId/avatar_${DateTime.now().millisecondsSinceEpoch}.$ext';

      return await uploadBytes(
        bucket: bucketPlayerAvatars,
        path: destPath,
        bytes: bytes,
        contentType: ext == 'png' ? 'image/png' : 'image/jpeg',
      );
    } on StoragePromotionException {
      rethrow;
    } catch (e) {
      throw StoragePromotionException(
        'Failed to promote approved photo to player-avatars: $e',
      );
    }
  }

  Future<void> deleteRef(String? ref) async {
    final parsed = parseRef(ref);
    if (parsed == null) return;
    await _client.storage.from(parsed.bucket).remove([parsed.path]);
    _cache.remove(ref);
  }

  Future<String?> resolveSignedUrl(
    String? ref, {
    int expiresInSeconds = 3600,
  }) async {
    if (ref == null || ref.isEmpty) return null;
    if (ref.startsWith('http://') || ref.startsWith('https://')) return ref;

    final parsed = parseRef(ref);
    if (parsed == null) return null;

    final now = DateTime.now();
    final cached = _cache[ref];
    if (cached != null &&
        cached.expiresAt.isAfter(now.add(const Duration(seconds: 60)))) {
      return cached.url;
    }

    final signedUrl = await _client.storage
        .from(parsed.bucket)
        .createSignedUrl(parsed.path, expiresInSeconds);

    _cache[ref] = _CachedSignedUrl(
      url: signedUrl,
      expiresAt: now.add(Duration(seconds: expiresInSeconds)),
    );
    return signedUrl;
  }

  void invalidate(String? ref) {
    if (ref == null) return;
    final cached = _cache.remove(ref);
    if (cached != null) {
      PaintingBinding.instance.imageCache.evict(NetworkImage(cached.url));
    }
  }
}

class _CachedSignedUrl {
  const _CachedSignedUrl({required this.url, required this.expiresAt});
  final String url;
  final DateTime expiresAt;
}

final storageUrlServiceProvider = Provider<StorageUrlService>((ref) {
  return StorageUrlService(ref.watch(supabaseClientProvider));
});

final signedStorageUrlProvider =
    FutureProvider.family<String?, String>((ref, refString) async {
  if (!ref.watch(supabaseReadyProvider)) {
    if (refString.startsWith('http://') || refString.startsWith('https://')) {
      return refString;
    }
    return null;
  }
  return ref.watch(storageUrlServiceProvider).resolveSignedUrl(refString);
});
