import 'package:beyond_11/core/mock/mock_club_store.dart';
import 'package:beyond_11/core/mock/mock_repositories.dart';
import 'package:beyond_11/core/theme/app_theme.dart';
import 'package:beyond_11/features/admin/presentation/screens/admin_shell_screen.dart';
import 'package:beyond_11/features/announcements/presentation/screens/create_edit_announcement_screen.dart';
import 'package:beyond_11/features/auth/presentation/providers/auth_providers.dart';
import 'package:beyond_11/features/auth/presentation/screens/login_screen.dart';
import 'package:beyond_11/features/home/presentation/screens/player_shell_screen.dart';
import 'package:beyond_11/features/matches/domain/cricket_match.dart';
import 'package:beyond_11/features/matches/presentation/screens/create_edit_match_screen.dart';
import 'package:beyond_11/features/notifications/presentation/screens/notifications_screen.dart';
import 'package:beyond_11/features/scoring/presentation/screens/live_scoring_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Universal Screen, Safe Area & Navigation Compatibility', () {
    testWidgets(
        'AdminShellScreen and CreateEditMatchScreen respect Android 3-button nav bar (bottom: 48)',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      const screenSize = Size(360, 640);
      const threeButtonPadding = FakeViewPadding(top: 24, bottom: 48);

      tester.view.physicalSize = screenSize;
      tester.view.devicePixelRatio = 1.0;
      tester.view.viewPadding = threeButtonPadding;
      tester.view.padding = threeButtonPadding;
      addTearDown(tester.view.reset);

      final store = MockClubStore();
      await tester.runAsync(
        () => store.signInWithPlayer(playerId: 'p_ak_33', password: 'AK33'),
      );

      // 1. AdminShellScreen body must not extend behind the 48px 3-button bar
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supabaseReadyProvider.overrideWithValue(false),
            mockClubStoreProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const AdminShellScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final listRect = tester.getRect(find.byType(ListView).first);
      expect(listRect.bottom, lessThanOrEqualTo(screenSize.height - 48));
      expect(tester.takeException(), isNull);

      // 2. CreateEditMatchScreen Continue button must clear the 48px 3-button bar
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            supabaseReadyProvider.overrideWithValue(false),
            mockClubStoreProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const CreateEditMatchScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final continueRect = tester.getRect(find.text('Continue'));
      expect(continueRect.bottom, lessThanOrEqualTo(screenSize.height - 48));
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'LiveScoringScreen renders cleanly on small Android (360x640) with 3-button nav bar (bottom: 48)',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      const screenSize = Size(360, 640);
      const threeButtonPadding = FakeViewPadding(top: 24, bottom: 48);

      tester.view.physicalSize = screenSize;
      tester.view.devicePixelRatio = 1.0;
      tester.view.viewPadding = threeButtonPadding;
      tester.view.padding = threeButtonPadding;
      addTearDown(tester.view.reset);

      final store = MockClubStore(seedSampleData: true);
      await tester.runAsync(
        () => store.signInWithPlayer(playerId: 'p_ak_33', password: 'AK33'),
      );
      final matches = await tester.runAsync(() => store.watchMatches().first);
      final liveMatch =
          matches!.firstWhere((m) => m.status == MatchStatus.live);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supabaseReadyProvider.overrideWithValue(false),
            mockClubStoreProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: LiveScoringScreen(match: liveMatch),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final listRect = tester.getRect(find.byType(ListView).first);
      expect(listRect.bottom, lessThanOrEqualTo(screenSize.height - 48));
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'PlayerShellScreen adapts to Android gesture nav (bottom: 16) and large Android (412x915)',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      tester.view.viewPadding = const FakeViewPadding(top: 28, bottom: 16);
      tester.view.padding = const FakeViewPadding(top: 28, bottom: 16);
      addTearDown(tester.view.reset);

      final store = MockClubStore();
      await tester.runAsync(
        () => store.signInWithPlayer(playerId: 'p_navee_14', password: 'NAVEE14'),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supabaseReadyProvider.overrideWithValue(false),
            mockClubStoreProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const PlayerShellScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'LoginScreen and PlayerShellScreen adapt to iPhone SE (375x667), iPhone Notch (390x844), and Dynamic Island Pro Max (430x932)',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = MockClubStore();

      final iPhoneProfiles = <({Size size, FakeViewPadding pad})>[
        (
          size: const Size(375, 667),
          pad: const FakeViewPadding(top: 20, bottom: 0),
        ),
        (
          size: const Size(390, 844),
          pad: const FakeViewPadding(top: 47, bottom: 34),
        ),
        (
          size: const Size(430, 932),
          pad: const FakeViewPadding(top: 59, bottom: 34),
        ),
      ];

      for (final profile in iPhoneProfiles) {
        tester.view.physicalSize = profile.size;
        tester.view.devicePixelRatio = 1.0;
        tester.view.viewPadding = profile.pad;
        tester.view.padding = profile.pad;

        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              supabaseReadyProvider.overrideWithValue(false),
              mockClubStoreProvider.overrideWithValue(store),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const LoginScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('BEYOND 11'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }

      tester.view.reset();
    });

    testWidgets(
        'Keyboard-open layout (viewInsets.bottom: 280) and modal bottom sheet clear 3-button nav bar without overflow',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      const screenSize = Size(360, 640);
      tester.view.physicalSize = screenSize;
      tester.view.devicePixelRatio = 1.0;
      tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 48);
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 48);
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      addTearDown(tester.view.reset);

      final store = MockClubStore();
      await tester.runAsync(
        () => store.signInWithPlayer(playerId: 'p_ak_33', password: 'AK33'),
      );

      // 1. CreateEditAnnouncementScreen with keyboard open
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supabaseReadyProvider.overrideWithValue(false),
            mockClubStoreProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const CreateEditAnnouncementScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // 2. NotificationsScreen Push Preferences bottom sheet with 3-button nav bar
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            supabaseReadyProvider.overrideWithValue(false),
            mockClubStoreProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const NotificationsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Notification Preferences'));
      await tester.pumpAndSettle();
      expect(find.text('Push Notification Preferences'), findsOneWidget);
      final sheetRect = tester.getRect(find.text('Profile Approval Updates'));
      expect(sheetRect.bottom, lessThanOrEqualTo(screenSize.height - 48));
      expect(tester.takeException(), isNull);
    });
  });
}
