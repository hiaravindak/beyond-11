import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/supabase_env_config.dart';
import 'core/constants/app_constants.dart';
import 'core/notifications/push_notification_service.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/admin/presentation/screens/profile_approval_requests_screen.dart';
import 'features/announcements/presentation/screens/announcements_screen.dart';
import 'features/auth/domain/app_user.dart';
import 'features/auth/presentation/providers/auth_providers.dart';
import 'features/matches/presentation/providers/match_providers.dart';
import 'features/matches/presentation/screens/match_detail_screen.dart';
import 'features/notifications/presentation/providers/notification_providers.dart';
import 'features/notifications/presentation/screens/notifications_screen.dart';
import 'features/players/presentation/providers/player_providers.dart';
import 'features/players/presentation/screens/player_detail_screen.dart';
import 'features/scoring/presentation/screens/match_scorecard_screen.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (_) {}
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  try {
    await Firebase.initializeApp();
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    debugPrint('[B11_FCM] Firebase.initializeApp() succeeded');
  } catch (e) {
    // Allow running without Firebase options in test/mock environments.
    debugPrint('[B11_FCM] Firebase.initializeApp() failed: ${e.runtimeType}');
  }

  if (SupabaseEnvConfig.isConfigured) {
    await Supabase.initialize(
      url: SupabaseEnvConfig.url,
      publishableKey: SupabaseEnvConfig.publishableKey,
    );
  }

  runApp(const ProviderScope(child: Beyond11App()));
}

/// Pure guard for notification deep-link navigation.
@visibleForTesting
bool canHandleNotificationTap({
  required AppUser? user,
  required bool isMockMode,
  required NotificationDestination destination,
}) {
  if (user == null) return false;
  if (!isMockMode && !user.isAccountStatusVerified) return false;
  if (destination == NotificationDestination.adminProfileRequests &&
      !user.role.isSuperAdmin) {
    return false;
  }
  return true;
}

/// Returns true once the router has settled onto an authenticated shell route
/// so terminated-state notification pushes do not race with splash redirects.
@visibleForTesting
bool isRouterReadyForNotificationTap(String currentPath) {
  return currentPath != '/' &&
      currentPath != '/login' &&
      currentPath != '/verify-account' &&
      currentPath != '/setup-required';
}

class Beyond11App extends ConsumerStatefulWidget {
  const Beyond11App({super.key});

  @override
  ConsumerState<Beyond11App> createState() => _Beyond11AppState();
}

class _Beyond11AppState extends ConsumerState<Beyond11App> {
  NotificationTapDestination? _pendingNotificationTap;
  bool _isDispatchingTap = false;
  GoRouter? _observedRouter;

  void _attachRouterListener(GoRouter router) {
    if (identical(_observedRouter, router)) return;
    _observedRouter?.routeInformationProvider.removeListener(_onRouterChanged);
    _observedRouter?.routerDelegate.removeListener(_onRouterChanged);
    _observedRouter = router;
    router.routeInformationProvider.addListener(_onRouterChanged);
    router.routerDelegate.addListener(_onRouterChanged);
  }

  void _onRouterChanged() {
    final router = _observedRouter;
    if (!mounted || router == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _flushPendingTapIfReady(router);
    });
  }

  @override
  void dispose() {
    _observedRouter?.routeInformationProvider.removeListener(_onRouterChanged);
    _observedRouter?.routerDelegate.removeListener(_onRouterChanged);
    _observedRouter = null;
    super.dispose();
  }

  void _scheduleOrNavigateFromTap(
    GoRouter router,
    NotificationTapDestination tap,
  ) {
    final currentUser = ref.read(authStateProvider).value;
    final isMockMode = ref.read(isMockModeProvider);
    final currentPath = router.routeInformationProvider.value.uri.path;
    if (!canHandleNotificationTap(
          user: currentUser,
          isMockMode: isMockMode,
          destination: tap.destination,
        ) ||
        !isRouterReadyForNotificationTap(currentPath)) {
      _pendingNotificationTap = tap;
      return;
    }
    if (_isDispatchingTap) return;
    _isDispatchingTap = true;
    _pendingNotificationTap = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        if (!mounted) return;
        _navigateFromNotificationTap(router, tap);
      } finally {
        _isDispatchingTap = false;
      }
    });
  }

  void _flushPendingTapIfReady(GoRouter router) {
    final pending = _pendingNotificationTap;
    if (pending == null) return;
    _scheduleOrNavigateFromTap(router, pending);
  }

  void _navigateFromNotificationTap(
    GoRouter router,
    NotificationTapDestination tap,
  ) {
    final currentUser = ref.read(authStateProvider).value;
    final isMockMode = ref.read(isMockModeProvider);
    if (!canHandleNotificationTap(
      user: currentUser,
      isMockMode: isMockMode,
      destination: tap.destination,
    )) {
      return;
    }

    final nav = router.routerDelegate.navigatorKey.currentState;
    if (nav == null) return;

    switch (tap.destination) {
      case NotificationDestination.matchDetail:
        if (tap.referenceId != null && tap.referenceId!.isNotEmpty) {
          nav.push(
            MaterialPageRoute<void>(
              builder: (_) => MatchDetailScreen(matchId: tap.referenceId!),
            ),
          );
          return;
        }
      case NotificationDestination.matchScorecard:
        if (tap.referenceId != null && tap.referenceId!.isNotEmpty) {
          final match = ref
              .read(matchesListProvider)
              .value
              ?.where((m) => m.id == tap.referenceId)
              .firstOrNull;
          if (match != null) {
            nav.push(
              MaterialPageRoute<void>(
                builder: (_) => MatchScorecardScreen(match: match),
              ),
            );
            return;
          }
        }
      case NotificationDestination.announcements:
        nav.push(
          MaterialPageRoute<void>(
            builder: (_) => const AnnouncementsScreen(),
          ),
        );
        return;
      case NotificationDestination.adminProfileRequests:
        nav.push(
          MaterialPageRoute<void>(
            builder: (_) => const ProfileApprovalRequestsScreen(),
          ),
        );
        return;
      case NotificationDestination.profile:
        final currentPlayer = ref.read(currentPlayerProfileProvider).value;
        if (currentPlayer != null) {
          nav.push(
            MaterialPageRoute<void>(
              builder: (_) => PlayerDetailScreen(playerId: currentPlayer.id),
            ),
          );
          return;
        }
      case NotificationDestination.notificationsCenter:
        break;
    }

    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => const NotificationsScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    _attachRouterListener(router);

    void initFcmFor(String uid) {
      final fcm = ref.read(fcmClientServiceProvider);
      unawaited(
        fcm.initializeForUser(
          uid,
          onForegroundMessage: (message) {
            ref.invalidate(userNotificationsProvider);
            final ctx = router.routerDelegate.navigatorKey.currentContext;
            final title = message.notification?.title ?? 'BEYOND 11';
            final body = message.notification?.body ?? '';
            if (ctx != null && ctx.mounted && body.isNotEmpty) {
              ScaffoldMessenger.maybeOf(ctx)?.showSnackBar(
                SnackBar(
                  content: Text('$title: $body'),
                  action: SnackBarAction(
                    label: 'View',
                    onPressed: () {
                      final resolved = resolveNotificationDestination(
                        type: message.data['type'] as String?,
                        referenceId: message.data['reference_id'] as String?,
                      );
                      _scheduleOrNavigateFromTap(router, resolved);
                    },
                  ),
                ),
              );
            }
          },
          onNotificationTap: (tap) {
            _scheduleOrNavigateFromTap(router, tap);
          },
        ),
      );
    }

    final initialUser = ref.read(authStateProvider).value;
    if (initialUser != null && ref.read(supabaseReadyProvider)) {
      initFcmFor(initialUser.uid);
    }

    ref.listen<AsyncValue<AppUser?>>(authStateProvider, (prev, next) {
      if (!ref.read(supabaseReadyProvider)) return;
      final fcm = ref.read(fcmClientServiceProvider);
      final prevUid = prev?.value?.uid;
      final nextUser = next.value;
      final nextUid = nextUser?.uid;

      if (prevUid != null && prevUid != nextUid && nextUid != null) {
        // Account switch without explicit signOut(): unlink previous user.
        unawaited(fcm.unlinkForUser(prevUid));
      } else if (prevUid != null && nextUid == null) {
        // AuthController.signOut() unlinks while JWT is still valid; this
        // ensures local listeners are disposed if session expired externally.
        _pendingNotificationTap = null;
        unawaited(fcm.dispose());
      }

      if (nextUid != null &&
          (prevUid != nextUid || (nextUser?.isAccountStatusVerified ?? false))) {
        initFcmFor(nextUid);
      }

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _flushPendingTapIfReady(router);
      });
    });

    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      routerConfig: router,
      builder: (context, child) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final overlayStyle = SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
          statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarDividerColor: Colors.transparent,
          systemNavigationBarIconBrightness:
              isDark ? Brightness.light : Brightness.dark,
          systemNavigationBarContrastEnforced: false,
        );
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlayStyle,
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
