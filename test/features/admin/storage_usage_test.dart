import 'package:beyond_11/core/mock/mock_club_store.dart';
import 'package:beyond_11/core/mock/mock_repositories.dart';
import 'package:beyond_11/core/theme/app_theme.dart';
import 'package:beyond_11/features/admin/data/storage_usage_repository.dart';
import 'package:beyond_11/features/admin/presentation/screens/storage_usage_screen.dart';
import 'package:beyond_11/features/auth/presentation/providers/auth_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('StorageUsageRepository & Screen', () {
    test('formatStorageBytes formats B, KB, MB, GB accurately', () {
      expect(formatStorageBytes(512), '512 B');
      expect(formatStorageBytes(2048), '2.0 KB');
      expect(formatStorageBytes(1048576), '1.00 MB');
      expect(formatStorageBytes(1073741824), '1.00 GB');
    });

    test('MockStorageUsageRepository enforces Super Admin permission',
        () async {
      final store = MockClubStore();
      final repo = MockStorageUsageRepository(store);

      expect(
        () => repo.fetchUsage(isSuperAdmin: false),
        throwsA(isA<StorageUsageException>()),
      );

      final report = await repo.fetchUsage(isSuperAdmin: true);
      expect(report.buckets.length, 5);
      expect(report.quotaBytes, isNull);
      expect(report.usagePercentage, isNull);
    });

    testWidgets('StorageUsageScreen blocks non-admin players', (tester) async {
      final store = MockClubStore();
      await tester.runAsync(
        () => store.signInWithPlayer(playerId: 'p_hari_01', password: 'HARI01'),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supabaseReadyProvider.overrideWithValue(false),
            mockClubStoreProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const StorageUsageScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Access denied'), findsOneWidget);
    });

    testWidgets('StorageUsageScreen renders 5 buckets for Super Admin AK #33',
        (tester) async {
      final store = MockClubStore();
      await tester.runAsync(
        () => store.signInWithPlayer(playerId: 'p_ak_33', password: 'AK33'),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supabaseReadyProvider.overrideWithValue(false),
            mockClubStoreProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const StorageUsageScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('player-avatars'), findsOneWidget);
      expect(find.text('profile-requests'), findsOneWidget);
      expect(find.text('announcements'), findsOneWidget);
      expect(find.text('performance-cards'), findsOneWidget);
      expect(find.text('gallery'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
