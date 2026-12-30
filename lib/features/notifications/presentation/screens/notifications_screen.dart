import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/notifications/push_notification_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/beyond_illustrations.dart';
import '../../../../core/widgets/editorial_components.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../admin/presentation/screens/profile_approval_requests_screen.dart';
import '../../../announcements/presentation/screens/announcements_screen.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../matches/presentation/providers/match_providers.dart';
import '../../../matches/presentation/screens/match_detail_screen.dart';
import '../../../players/presentation/providers/player_providers.dart';
import '../../../players/presentation/screens/player_detail_screen.dart';
import '../../../scoring/presentation/screens/match_scorecard_screen.dart';
import '../providers/notification_providers.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notificationsAsync = ref.watch(userNotificationsProvider);
    final unreadCount = ref.watch(unreadNotificationCountProvider);
    final currentUser = ref.watch(authStateProvider).value;
    final permDenied = ref.watch(supabaseReadyProvider) &&
        ref.watch(fcmClientServiceProvider).lastPermissionStatus ==
            AuthorizationStatus.denied;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (unreadCount > 0 && currentUser != null)
            TextButton(
              onPressed: () => ref
                  .read(notificationRepositoryProvider)
                  .markAllAsRead(currentUser.uid),
              child: const Text('Mark all read'),
            ),
          IconButton(
            tooltip: 'Notification Preferences',
            onPressed: () => _showPreferencesSheet(context, ref),
            icon: const Icon(Icons.tune_rounded),
          ),
        ],
      ),
      body: ResponsiveContent(
        maxWidth: 760,
        child: notificationsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => ErrorStateView(message: 'Error: $err'),
          data: (items) {
            if (items.isEmpty) {
              return const EmptyStateView(
                icon: Icons.notifications_none_rounded,
                illustration: BeyondIllustrationType.updates,
                title: 'All Caught Up',
                message:
                    'Match alerts, profile review updates, and team notices appear here.',
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.all(AppSpacing.md),
              itemCount: items.length + (permDenied ? 1 : 0),
              separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
              itemBuilder: (context, index) {
                if (permDenied && index == 0) {
                  return EditorialNoticeBanner(
                    message:
                        'Android notifications are disabled. Enable them in Settings to receive match & approval alerts.',
                    icon: Icons.notifications_off_outlined,
                    color: AppColors.warning,
                    actionLabel: 'Open Settings',
                    onAction: FcmClientService.openNotificationSettings,
                  );
                }
                final item = items[permDenied ? index - 1 : index];
                final timeText = item.createdAt != null
                    ? DateFormat('dd MMM, hh:mm a').format(item.createdAt!)
                    : '';
                final isUnread = !item.isRead;
                final borderColor = isUnread
                    ? AppColors.goldPrimary
                    : (isDark ? AppColors.darkBorder : AppColors.lightBorder);

                return Container(
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.darkSurface
                        : AppColors.lightSurface,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    border: Border.all(
                      color: borderColor,
                      width: isUnread ? 1.4 : 1,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      if (isUnread) {
                        ref
                            .read(notificationRepositoryProvider)
                            .markAsRead(item.id);
                      }
                      final tap = resolveNotificationDestination(
                        type: item.type,
                        referenceId: item.requestId,
                      );
                      _openDestination(context, ref, tap);
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Icon(
                              isUnread
                                  ? Icons.notifications_active_rounded
                                  : Icons.notifications_none_rounded,
                              size: 20,
                              color: isUnread
                                  ? AppColors.goldPrimary
                                  : (isDark
                                      ? AppColors.darkTextSecondary
                                      : AppColors.lightTextSecondary),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        item.title,
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                          fontWeight: isUnread
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    if (isUnread)
                                      Container(
                                        width: 8,
                                        height: 8,
                                        decoration: const BoxDecoration(
                                          color: AppColors.goldPrimary,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  item.body,
                                  style: theme.textTheme.bodyMedium,
                                ),
                                if (timeText.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    timeText,
                                    style: theme.textTheme.labelSmall,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  void _openDestination(
    BuildContext context,
    WidgetRef ref,
    NotificationTapDestination tap,
  ) {
    final nav = Navigator.of(context);
    switch (tap.destination) {
      case NotificationDestination.matchDetail:
        if (tap.referenceId != null && tap.referenceId!.isNotEmpty) {
          nav.push(
            MaterialPageRoute<void>(
              builder: (_) => MatchDetailScreen(matchId: tap.referenceId!),
            ),
          );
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
          } else {
            nav.push(
              MaterialPageRoute<void>(
                builder: (_) => MatchDetailScreen(matchId: tap.referenceId!),
              ),
            );
          }
        }
      case NotificationDestination.announcements:
        nav.push(
          MaterialPageRoute<void>(
            builder: (_) => const AnnouncementsScreen(),
          ),
        );
      case NotificationDestination.adminProfileRequests:
        nav.push(
          MaterialPageRoute<void>(
            builder: (_) => const ProfileApprovalRequestsScreen(),
          ),
        );
      case NotificationDestination.profile:
        final currentPlayer = ref.read(currentPlayerProfileProvider).value;
        if (currentPlayer != null) {
          nav.push(
            MaterialPageRoute<void>(
              builder: (_) => PlayerDetailScreen(playerId: currentPlayer.id),
            ),
          );
        }
      case NotificationDestination.notificationsCenter:
        break;
    }
  }

  Future<void> _showPreferencesSheet(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final user = ref.read(authStateProvider).value;
    if (user == null) return;
    final repo = ref.read(pushNotificationRepositoryProvider);
    var prefs = await repo.fetchPreferences(user.uid);
    if (!context.mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.md,
              MediaQuery.viewInsetsOf(ctx).bottom + AppSpacing.md,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Push Notification Preferences',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: AppSpacing.xs),
                SwitchListTile(
                  title: const Text('Match Scheduled & Updates'),
                  value: prefs.matchScheduled,
                  onChanged: (v) async {
                    setSheetState(
                      () => prefs = prefs.copyWith(matchScheduled: v),
                    );
                    await repo.savePreferences(user.uid, prefs);
                  },
                ),
                SwitchListTile(
                  title: const Text('Match Start & Live Milestones'),
                  value: prefs.matchLive,
                  onChanged: (v) async {
                    setSheetState(() => prefs = prefs.copyWith(matchLive: v));
                    await repo.savePreferences(user.uid, prefs);
                  },
                ),
                SwitchListTile(
                  title: const Text('Match Results'),
                  value: prefs.matchResult,
                  onChanged: (v) async {
                    setSheetState(
                      () => prefs = prefs.copyWith(matchResult: v),
                    );
                    await repo.savePreferences(user.uid, prefs);
                  },
                ),
                SwitchListTile(
                  title: const Text('Team Announcements'),
                  value: prefs.announcements,
                  onChanged: (v) async {
                    setSheetState(
                      () => prefs = prefs.copyWith(announcements: v),
                    );
                    await repo.savePreferences(user.uid, prefs);
                  },
                ),
                SwitchListTile(
                  title: const Text('Profile Approval Updates'),
                  value: prefs.profileUpdates,
                  onChanged: (v) async {
                    setSheetState(
                      () => prefs = prefs.copyWith(profileUpdates: v),
                    );
                    await repo.savePreferences(user.uid, prefs);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
