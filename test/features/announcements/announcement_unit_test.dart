import 'package:beyond_11/features/announcements/domain/announcement.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AnnouncementCategory', () {
    test('parses all supported categories', () {
      expect(
        AnnouncementCategory.fromString('matchDay'),
        AnnouncementCategory.matchDay,
      );
      expect(
        AnnouncementCategory.fromString('Practice'),
        AnnouncementCategory.practice,
      );
      expect(
        AnnouncementCategory.fromString('tournament'),
        AnnouncementCategory.tournament,
      );
      expect(
        AnnouncementCategory.fromString('meeting'),
        AnnouncementCategory.meeting,
      );
      expect(
        AnnouncementCategory.fromString('importantUpdate'),
        AnnouncementCategory.importantUpdate,
      );
      expect(
        AnnouncementCategory.fromString('unknown'),
        AnnouncementCategory.general,
      );
    });
  });

  group('Announcement.isActiveAt', () {
    test('respects optional expiryDate', () {
      final now = DateTime(2026, 12, 29, 12);
      final noExpiry = Announcement(
        id: '1',
        title: 'Practice',
        description: 'Net session',
        category: AnnouncementCategory.practice,
        announcementDate: now,
        publishedBy: 'ak',
      );
      final expired = Announcement(
        id: '2',
        title: 'Old',
        description: 'Expired',
        category: AnnouncementCategory.general,
        announcementDate: now.subtract(const Duration(days: 5)),
        expiryDate: now.subtract(const Duration(hours: 1)),
        publishedBy: 'ak',
      );

      expect(noExpiry.isActiveAt(now), isTrue);
      expect(expired.isActiveAt(now), isFalse);
    });
  });
}
