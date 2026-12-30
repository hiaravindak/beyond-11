import 'package:beyond_11/features/announcements/domain/announcement.dart';
import 'package:beyond_11/features/announcements/presentation/providers/announcement_providers.dart';
import 'package:beyond_11/features/auth/domain/app_user.dart';
import 'package:beyond_11/features/auth/domain/user_role.dart';
import 'package:beyond_11/features/auth/presentation/providers/auth_providers.dart';
import 'package:beyond_11/features/scoring/presentation/providers/scoring_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  group('readAnnouncementIdsProvider', () {
    test('persists read announcement IDs per user in SharedPreferences',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      const user = AppUser(
        uid: 'u_ak_33',
        email: 'ak@beyond11.com',
        displayName: 'AK',
        role: UserRole.superAdmin,
      );

      final container = ProviderContainer(
        overrides: [
          authStateProvider.overrideWith((ref) => Stream.value(user)),
          sharedPreferencesProvider.overrideWith((ref) async => prefs),
        ],
      );
      addTearDown(container.dispose);

      container.listen(authStateProvider, (_, _) {});
      container.listen(sharedPreferencesProvider, (_, _) {});
      await container.read(authStateProvider.future);
      await container.read(sharedPreferencesProvider.future);

      expect(container.read(readAnnouncementIdsProvider), isEmpty);
      await container
          .read(readAnnouncementIdsProvider.notifier)
          .markRead('ann_100');

      expect(container.read(readAnnouncementIdsProvider), {'ann_100'});
      expect(
        prefs.getStringList('b11_read_announcements_u_ak_33'),
        ['ann_100'],
      );
    });
  });
}
