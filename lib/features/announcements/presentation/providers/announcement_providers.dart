import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/mock/mock_repositories.dart';
import '../../../../core/storage/storage_url_service.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../scoring/presentation/providers/scoring_providers.dart';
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

class ReadAnnouncementsNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    final user = ref.watch(authStateProvider).value;
    final prefs = ref.watch(sharedPreferencesProvider).value;
    if (user == null || prefs == null) return const {};
    return (prefs.getStringList(_prefsKey(user.uid)) ?? const []).toSet();
  }

  static String _prefsKey(String uid) => 'b11_read_announcements_$uid';

  Future<void> markRead(String announcementId) async {
    if (state.contains(announcementId)) return;
    state = {...state, announcementId};
    final user = ref.read(authStateProvider).value;
    final prefs = ref.read(sharedPreferencesProvider).value;
    if (user != null && prefs != null) {
      await prefs.setStringList(_prefsKey(user.uid), state.toList());
    }
  }
}

final readAnnouncementIdsProvider =
    NotifierProvider<ReadAnnouncementsNotifier, Set<String>>(
  ReadAnnouncementsNotifier.new,
);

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
