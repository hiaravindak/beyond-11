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

class Beyond11App extends ConsumerWidget {
  const Beyond11App({super.key});

  void _navigateFromNotificationTap(
    WidgetRef ref,
    GoRouter router,
    NotificationTapDestination tap,
  ) {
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
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);

    void initFcmFor(String uid) {
      final fcm = ref.read(fcmClientServiceProvider);
      if (fcm.activeUserId == uid) return;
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
                      _navigateFromNotificationTap(ref, router, resolved);
                    },
                  ),
                ),
              );
            }
          },
          onNotificationTap: (tap) {
            _navigateFromNotificationTap(ref, router, tap);
          },
        ),
      );
    }

    final initialUid = ref.read(authStateProvider).value?.uid;
    if (initialUid != null && ref.read(supabaseReadyProvider)) {
      initFcmFor(initialUid);
    }

    ref.listen<AsyncValue<AppUser?>>(authStateProvider, (prev, next) {
      if (!ref.read(supabaseReadyProvider)) return;
      final fcm = ref.read(fcmClientServiceProvider);
      final prevUid = prev?.value?.uid;
      final nextUid = next.value?.uid;

      if (prevUid != null && prevUid != nextUid && nextUid != null) {
        // Account switch without explicit signOut(): unlink previous user.
        unawaited(fcm.unlinkForUser(prevUid));
      } else if (prevUid != null && nextUid == null) {
        // AuthController.signOut() unlinks while JWT is still valid; this
        // ensures local listeners are disposed if session expired externally.
        unawaited(fcm.dispose());
      }

      if (nextUid != null && prevUid != nextUid) {
        initFcmFor(nextUid);
      }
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
