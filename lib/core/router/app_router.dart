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
import '../theme/app_spacing.dart';
import '../theme/beyond_page_transitions.dart';
import '../widgets/app_dialogs.dart';
import '../widgets/beyond_logo.dart';
import '../widgets/editorial_components.dart';

/// Pure route guard helper so role and verification redirection can be unit-tested cleanly.
String? resolveAuthRedirect({
  required bool firebaseReady,
  required bool isAuthLoading,
  required AppUser? user,
  required String currentLocation,
  bool isMockMode = false,
}) {
  if (!firebaseReady) {
    return currentLocation == '/setup-required' ? null : '/setup-required';
  }

  if (isAuthLoading) return null;

  if (user == null) {
    return currentLocation == '/login' ? null : '/login';
  }

  if (!isMockMode && !user.isAccountStatusVerified) {
    return currentLocation == '/verify-account' ? null : '/verify-account';
  }

  final targetHome = user.role.isSuperAdmin ? '/admin' : '/home';

  if (currentLocation == '/login' ||
      currentLocation == '/setup-required' ||
      currentLocation == '/verify-account' ||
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
    ref.listen<bool>(isMockModeProvider, (_, _) {
      notifyListeners();
    });
    ref.listen<bool>(supabaseReadyProvider, (_, _) {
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
        isMockMode: isMockMode,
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
        path: '/verify-account',
        pageBuilder: (context, state) => buildBeyondTransitionPage(
          key: state.pageKey,
          child: const AccountVerificationRequiredScreen(),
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

/// Shown when an authenticated session cannot yet be verified active by the server.
class AccountVerificationRequiredScreen extends ConsumerWidget {
  const AccountVerificationRequiredScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authController = ref.watch(authControllerProvider);
    final authError = ref.watch(authErrorProvider);
    final isLoading = authController.isLoading;
    final theme = Theme.of(context);

    return DoubleBackExitScope(
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Center(child: BeyondLogo(size: 84)),
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          'Account Verification Required',
                          style: theme.textTheme.titleLarge,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'We could not reach the BEYOND 11 server to confirm your active account status. Check your internet connection and retry.',
                          style: theme.textTheme.bodyMedium,
                          textAlign: TextAlign.center,
                        ),
                        if (authError != null) ...[
                          const SizedBox(height: AppSpacing.md),
                          EditorialNoticeBanner(
                            message: authError,
                            icon: Icons.wifi_off_rounded,
                            color: AppColors.warning,
                            actionLabel: 'Dismiss',
                            onAction: () {
                              ref.read(authErrorProvider.notifier).clear();
                              ref
                                  .read(authControllerProvider.notifier)
                                  .clearError();
                            },
                          ),
                        ],
                        const SizedBox(height: AppSpacing.lg),
                        FilledButton.icon(
                          onPressed: isLoading
                              ? null
                              : () => ref
                                  .read(authControllerProvider.notifier)
                                  .retryVerification(),
                          icon: isLoading
                              ? const SizedBox(
                                  height: 18,
                                  width: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.refresh_rounded),
                          label: Text(
                            isLoading
                                ? 'Verifying Account...'
                                : 'Retry Verification',
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        OutlinedButton.icon(
                          onPressed: isLoading
                              ? null
                              : () => ref
                                  .read(authControllerProvider.notifier)
                                  .signOut(),
                          icon: const Icon(Icons.logout_rounded),
                          label: const Text('Sign Out'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
