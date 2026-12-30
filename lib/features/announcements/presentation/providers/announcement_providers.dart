import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/mock/mock_repositories.dart';
import '../../../../core/storage/storage_url_service.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/announcement_repository.dart';
import '../../data/supabase_announcement_repository.dart';
import '../../domain/announcement.dart';

final announcementRepositoryProvider = Provider<AnnouncementRepository>((ref) {
  final isReady = ref.watch(supabaseReadyProvider);
  if (!isReady) {
    return MockAnnouncementRepository(ref.watch(mockClubStoreProvider));
  }
  return SupabaseAnnouncementRepository(
    client: ref.watch(supabaseClientProvider),
    storage: ref.watch(storageUrlServiceProvider),
  );
});

final announcementsListProvider = StreamProvider<List<Announcement>>((ref) {
  return ref.watch(announcementRepositoryProvider).watchAnnouncements();
});

final activeAnnouncementsProvider = Provider<List<Announcement>>((ref) {
  final all = ref.watch(announcementsListProvider).value ?? const [];
  final now = DateTime.now();
  return all.where((a) => a.isActiveAt(now)).toList();
});

final latestAnnouncementProvider = Provider<Announcement?>((ref) {
  final active = ref.watch(activeAnnouncementsProvider);
  return active.isEmpty ? null : active.first;
});

class AnnouncementController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<bool> create({
    required String title,
    required String description,
    required AnnouncementCategory category,
    required DateTime announcementDate,
    required String publishedBy,
    required String publishedByName,
    DateTime? expiryDate,
    Uint8List? imageBytes,
    String? matchId,
    bool sendPushNotification = true,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(announcementRepositoryProvider).createAnnouncement(
            title: title,
            description: description,
            category: category,
            announcementDate: announcementDate,
            publishedBy: publishedBy,
            publishedByName: publishedByName,
            expiryDate: expiryDate,
            imageBytes: imageBytes,
            matchId: matchId,
            sendPushNotification: sendPushNotification,
          );
    });
    return !state.hasError;
  }

  Future<bool> updateAnnouncement({
    required String id,
    required String title,
    required String description,
    required AnnouncementCategory category,
    required DateTime announcementDate,
    DateTime? expiryDate,
    Uint8List? newImageBytes,
    String? matchId,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(announcementRepositoryProvider).updateAnnouncement(
            id: id,
            title: title,
            description: description,
            category: category,
            announcementDate: announcementDate,
            expiryDate: expiryDate,
            newImageBytes: newImageBytes,
            matchId: matchId,
          );
    });
    return !state.hasError;
  }

  Future<bool> delete(String id) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(announcementRepositoryProvider).deleteAnnouncement(id);
    });
    return !state.hasError;
  }
}

final announcementControllerProvider =
    AsyncNotifierProvider<AnnouncementController, void>(
  AnnouncementController.new,
);
