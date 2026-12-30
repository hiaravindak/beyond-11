import 'package:beyond_11/core/mock/mock_club_store.dart';
import 'package:beyond_11/core/mock/mock_repositories.dart';
import 'package:beyond_11/core/theme/app_theme.dart';
import 'package:beyond_11/features/admin/presentation/screens/admin_shell_screen.dart';
import 'package:beyond_11/features/auth/presentation/providers/auth_providers.dart';
import 'package:beyond_11/features/home/presentation/screens/player_shell_screen.dart';
import 'package:beyond_11/features/players/presentation/screens/players_directory_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('PlayerShellScreen uses NavigationBar on Moto G54 width (412x915)',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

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
          home: const PlayerShellScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('PlayerShellScreen switches to NavigationRail on tablet (900x700)',
      (tester) async {
    tester.view.physicalSize = const Size(900, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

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
          theme: AppTheme.dark,
          home: const PlayerShellScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AdminShellScreen and PlayersDirectoryScreen adapt cleanly on 840x700',
      (tester) async {
    tester.view.physicalSize = const Size(840, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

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
          home: const AdminShellScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Squad Operations'), findsNothing);
    expect(find.text('SQUAD OPERATIONS'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          supabaseReadyProvider.overrideWithValue(false),
          mockClubStoreProvider.overrideWithValue(store),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: PlayersDirectoryScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(GridView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
