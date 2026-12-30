import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/storage/storage_url_service.dart';
import '../domain/gallery_item.dart';

abstract interface class GalleryRepository {
  Stream<List<GalleryItem>> watchGalleryItems();

  Future<void> uploadMedia({
    required String title,
    String? caption,
    required GalleryMediaType mediaType,
    required Uint8List bytes,
    required String fileExtension,
    String? matchId,
  });

  Future<void> deleteItem(GalleryItem item);
}

class SupabaseGalleryRepository implements GalleryRepository {
  SupabaseGalleryRepository({
    required this.client,
    required this.storage,
  });

  final SupabaseClient client;
  final StorageUrlService storage;

  @override
  Stream<List<GalleryItem>> watchGalleryItems() {
    return client
        .from('gallery_items')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .map((rows) => rows.map(GalleryItem.fromSupabase).toList());
  }

  @override
  Future<void> uploadMedia({
    required String title,
    String? caption,
    required GalleryMediaType mediaType,
    required Uint8List bytes,
    required String fileExtension,
    String? matchId,
  }) async {
    final uid = client.auth.currentUser?.id;
    if (uid == null) {
      throw StateError('Authentication required to upload gallery items.');
    }

    final cleanExt = fileExtension.replaceAll('.', '').toLowerCase();
    final isVideo = mediaType == GalleryMediaType.highlight &&
        (cleanExt == 'mp4' || cleanExt == 'mov' || cleanExt == 'webm');
    final folder = isVideo ? 'highlights' : 'photos';
    final path =
        '$folder/${DateTime.now().millisecondsSinceEpoch}.$cleanExt';

    final mediaRef = await storage.uploadBytes(
      bucket: StorageUrlService.bucketGallery,
      path: path,
      bytes: bytes,
      contentType: isVideo
          ? 'video/mp4'
          : (cleanExt == 'png' ? 'image/png' : 'image/jpeg'),
    );

    await client.from('gallery_items').insert({
      'title': title.trim(),
      'caption': caption?.trim().isEmpty ?? true ? null : caption?.trim(),
      'media_type': mediaType.name,
      'media_url': mediaRef,
      'thumbnail_url': isVideo ? null : mediaRef,
      'match_id': matchId,
      'uploaded_by': uid,
    });
  }

  @override
  Future<void> deleteItem(GalleryItem item) async {
    await client.from('gallery_items').delete().eq('id', item.id);
    await storage.deleteRef(item.mediaUrl);
    if (item.thumbnailUrl != null && item.thumbnailUrl != item.mediaUrl) {
      await storage.deleteRef(item.thumbnailUrl);
    }
  }
}

class UnconfiguredGalleryRepository implements GalleryRepository {
  @override
  Stream<List<GalleryItem>> watchGalleryItems() => Stream.value(const []);

  @override
  Future<void> uploadMedia({
    required String title,
    String? caption,
    required GalleryMediaType mediaType,
    required Uint8List bytes,
    required String fileExtension,
    String? matchId,
  }) async {
    throw StateError('Supabase is not configured.');
  }

  @override
  Future<void> deleteItem(GalleryItem item) async {}
}
