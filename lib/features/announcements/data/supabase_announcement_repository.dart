import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/notifications/push_notification_service.dart';

import '../../../core/storage/storage_url_service.dart';
import '../domain/announcement.dart';
import 'announcement_repository.dart';

class SupabaseAnnouncementRepository implements AnnouncementRepository {
  SupabaseAnnouncementRepository({
    required this.client,
    required this.storage,
  });

  final SupabaseClient client;
  final StorageUrlService storage;

  @override
  Stream<List<Announcement>> watchAnnouncements() {
    return client
        .from('announcements')
        .stream(primaryKey: ['id'])
        .order('published_at', ascending: false)
        .map((rows) => rows.map(Announcement.fromSupabase).toList());
  }

  @override
  Future<void> createAnnouncement({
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
    String? imageRef;
    if (imageBytes != null) {
      imageRef = await storage.uploadBytes(
        bucket: StorageUrlService.bucketAnnouncements,
        path: 'covers/${DateTime.now().millisecondsSinceEpoch}.jpg',
        bytes: imageBytes,
        contentType: 'image/jpeg',
      );
    }

    final inserted = await client
        .from('announcements')
        .insert({
          'title': title.trim(),
          'description': description.trim(),
          'category': category.name,
          'announcement_date': announcementDate.toUtc().toIso8601String(),
          'expiry_date': expiryDate?.toUtc().toIso8601String(),
          'image_url': imageRef,
          'match_id': matchId,
          'published_by': client.auth.currentUser?.id ?? publishedBy,
          'published_by_name': publishedByName,
          'send_push_notification': sendPushNotification,
          'push_sent': false,
        })
        .select('id')
        .single();

    final announcementId = inserted['id'] as String?;

    if (sendPushNotification && announcementId != null) {
      // Fan out in-app notifications to active linked users who have not
      // opted out of announcement notifications, without blocking publish.
      try {
        final users = await client
            .from('users')
            .select('id')
            .eq('is_active', true);
        final activeIds = (users as List<dynamic>)
            .map((u) => u['id'] as String?)
            .whereType<String>()
            .toList();

        if (activeIds.isNotEmpty) {
          final prefs = await client
              .from('notification_preferences')
              .select('user_id, announcements')
              .inFilter('user_id', activeIds);
          final optedOut = (prefs as List<dynamic>)
              .where((p) => p['announcements'] == false)
              .map((p) => p['user_id'] as String?)
              .whereType<String>()
              .toSet();

          final rows = activeIds
              .where((uid) => !optedOut.contains(uid))
              .map(
                (uid) => {
                  'recipient_user_id': uid,
                  'title': title.trim(),
                  'body': description.trim(),
                  'type': 'announcement',
                  'reference_id': announcementId,
                  'is_read': false,
                },
              )
              .toList();
          if (rows.isNotEmpty) {
            await client.from('notifications').insert(rows);
          }
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('Announcement in-app notification fan-out skipped: $e');
        }
      }

      await invokePushNotificationSafely(
        client,
        contextLabel: 'announcement($announcementId)',
        body: {
          'type': 'announcement',
          'title': title.trim(),
          'body': description.trim(),
          'reference_id': announcementId,
          'idempotency_key': 'announcement:$announcementId',
        },
      );
    }
  }

  @override
  Future<void> updateAnnouncement({
    required String id,
    required String title,
    required String description,
    required AnnouncementCategory category,
    required DateTime announcementDate,
    DateTime? expiryDate,
    Uint8List? newImageBytes,
    String? matchId,
  }) async {
    final data = <String, dynamic>{
      'title': title.trim(),
      'description': description.trim(),
      'category': category.name,
      'announcement_date': announcementDate.toUtc().toIso8601String(),
      'expiry_date': expiryDate?.toUtc().toIso8601String(),
      'match_id': matchId,
    };

    if (newImageBytes != null) {
      data['image_url'] = await storage.uploadBytes(
        bucket: StorageUrlService.bucketAnnouncements,
        path: 'covers/${id}_${DateTime.now().millisecondsSinceEpoch}.jpg',
        bytes: newImageBytes,
        contentType: 'image/jpeg',
      );
    }

    await client.from('announcements').update(data).eq('id', id);
  }

  @override
  Future<void> deleteAnnouncement(String id) async {
    await client.from('announcements').delete().eq('id', id);
  }
}
