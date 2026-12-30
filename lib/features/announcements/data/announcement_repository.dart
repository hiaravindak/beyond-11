import 'dart:typed_data';

import '../domain/announcement.dart';

abstract interface class AnnouncementRepository {
  Stream<List<Announcement>> watchAnnouncements();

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
  });

  Future<void> updateAnnouncement({
    required String id,
    required String title,
    required String description,
    required AnnouncementCategory category,
    required DateTime announcementDate,
    DateTime? expiryDate,
    Uint8List? newImageBytes,
    String? matchId,
  });

  Future<void> deleteAnnouncement(String id);
}

class UnconfiguredAnnouncementRepository implements AnnouncementRepository {
  @override
  Stream<List<Announcement>> watchAnnouncements() => Stream.value(const []);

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
  }) async {}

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
  }) async {}

  @override
  Future<void> deleteAnnouncement(String id) async {}
}
