import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/mock/mock_repositories.dart';
import '../../../../core/storage/storage_url_service.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/gallery_repository.dart';
import '../../domain/gallery_item.dart';

final galleryRepositoryProvider = Provider<GalleryRepository>((ref) {
  final isReady = ref.watch(supabaseReadyProvider);
  if (!isReady) return MockGalleryRepository(ref.watch(mockClubStoreProvider));
  return SupabaseGalleryRepository(
    client: ref.watch(supabaseClientProvider),
    storage: ref.watch(storageUrlServiceProvider),
  );
});

final galleryItemsProvider = StreamProvider<List<GalleryItem>>((ref) {
  return ref.watch(galleryRepositoryProvider).watchGalleryItems();
});

class GalleryController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<bool> uploadMedia({
    required String title,
    String? caption,
    required GalleryMediaType mediaType,
    required Uint8List bytes,
    required String fileExtension,
    String? matchId,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(galleryRepositoryProvider).uploadMedia(
            title: title,
            caption: caption,
            mediaType: mediaType,
            bytes: bytes,
            fileExtension: fileExtension,
            matchId: matchId,
          );
    });
    return !state.hasError;
  }

  Future<bool> deleteItem(GalleryItem item) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(galleryRepositoryProvider).deleteItem(item);
    });
    return !state.hasError;
  }
}

final galleryControllerProvider =
    AsyncNotifierProvider<GalleryController, void>(GalleryController.new);
