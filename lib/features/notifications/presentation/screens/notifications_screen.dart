import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/notifications/push_notification_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/beyond_illustrations.dart';
import '../../../../core/widgets/editorial_components.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../providers/notification_providers.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notificationsAsync = ref.watch(userNotificationsProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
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
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
              itemBuilder: (context, index) {
                final item = items[index];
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
