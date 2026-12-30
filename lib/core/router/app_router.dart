import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/admin/presentation/screens/admin_shell_screen.dart';
import '../../features/auth/domain/app_user.dart';
import '../../features/auth/presentation/providers/auth_providers.dart';
import '../../features/auth/presentation/screens/firebase_setup_required_screen.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/home/presentation/screens/player_shell_screen.dart';
import '../theme/app_colors.dart';
import '../theme/beyond_page_transitions.dart';
import '../widgets/beyond_logo.dart';

/// Pure route guard helper so role redirection can be unit-tested cleanly.
String? resolveAuthRedirect({
  required bool firebaseReady,
  required bool isAuthLoading,
  required AppUser? user,
  required String currentLocation,
}) {
  if (!firebaseReady) {
    return currentLocation == '/setup-required' ? null : '/setup-required';
  }

  if (isAuthLoading) return null;

  if (user == null) {
    return currentLocation == '/login' ? null : '/login';
  }

  final targetHome = user.role.isSuperAdmin ? '/admin' : '/home';

  if (currentLocation == '/login' ||
      currentLocation == '/setup-required' ||
      currentLocation == '/') {
    return targetHome;
  }

  // Enforce strict role separation: players cannot access /admin.
  if (currentLocation.startsWith('/admin') && !user.role.isSuperAdmin) {
    return '/home';
  }

  return null;
}

class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(Ref ref) {
    ref.listen<AsyncValue<AppUser?>>(authStateProvider, (_, _) {
      notifyListeners();
    });
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    initialLocation: '/',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final supabaseReady = ref.read(supabaseReadyProvider);
      final isMockMode = ref.read(isMockModeProvider);
      final authAsync = ref.read(authStateProvider);
      return resolveAuthRedirect(
        firebaseReady: supabaseReady || isMockMode,
        isAuthLoading: authAsync.isLoading,
        user: authAsync.value,
        currentLocation: state.matchedLocation,
      );
    },
    routes: [
      GoRoute(
        path: '/',
        pageBuilder: (context, state) => buildBeyondTransitionPage(
          key: state.pageKey,
          child: const _StartupSplashScreen(),
        ),
      ),
      GoRoute(
        path: '/setup-required',
        pageBuilder: (context, state) => buildBeyondTransitionPage(
          key: state.pageKey,
          child: const FirebaseSetupRequiredScreen(),
        ),
      ),
      GoRoute(
        path: '/login',
        pageBuilder: (context, state) => buildBeyondTransitionPage(
          key: state.pageKey,
          child: const LoginScreen(),
        ),
      ),
      GoRoute(
        path: '/admin',
        pageBuilder: (context, state) => buildBeyondTransitionPage(
          key: state.pageKey,
          child: const AdminShellScreen(),
        ),
      ),
      GoRoute(
        path: '/home',
        pageBuilder: (context, state) => buildBeyondTransitionPage(
          key: state.pageKey,
          child: const PlayerShellScreen(),
        ),
      ),
    ],
  );
});

class _StartupSplashScreen extends StatelessWidget {
  const _StartupSplashScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppColors.navyPrimary,
      body: SafeArea(
        child: Center(
          child: BeyondLogo(size: 108),
        ),
      ),
    );
  }
}
