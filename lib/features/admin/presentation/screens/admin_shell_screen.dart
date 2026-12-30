import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/storage/storage_url_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/updates/app_update_dialog.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/widgets/beyond_logo.dart';
import '../../../../core/widgets/editorial_components.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../announcements/presentation/providers/announcement_providers.dart';
import '../../../announcements/presentation/screens/announcements_screen.dart';
import '../../../announcements/presentation/screens/create_edit_announcement_screen.dart';
import '../../../announcements/presentation/widgets/announcement_card.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../gallery/presentation/screens/gallery_screen.dart';
import '../../../matches/presentation/providers/match_providers.dart';
import '../../../matches/presentation/screens/create_edit_match_screen.dart';
import '../../../matches/presentation/screens/manage_playing_xi_screen.dart';
import '../../../matches/presentation/screens/matches_screen.dart';
import '../../../scoring/presentation/screens/live_scoring_screen.dart';
import '../../../notifications/presentation/providers/notification_providers.dart';
import '../../../notifications/presentation/screens/notifications_screen.dart';
import '../../../players/presentation/providers/player_providers.dart';
import '../../../players/presentation/screens/players_directory_screen.dart';
import '../../../statistics/presentation/screens/statistics_screen.dart';
import 'add_player_screen.dart';
import 'profile_approval_requests_screen.dart';
import 'storage_usage_screen.dart';

/// Exclusive Super Admin (AK - #33) Operations Console & Club Management.
class AdminShellScreen extends ConsumerStatefulWidget {
  const AdminShellScreen({
    super.key,
    this.onExitApp,
  });

  final Future<void> Function()? onExitApp;

  @override
  ConsumerState<AdminShellScreen> createState() => _AdminShellScreenState();
}

class _AdminShellScreenState extends ConsumerState<AdminShellScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppUpdatePromptDialog.showIfAvailable(context, ref);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      ref.invalidate(playersListProvider);
      ref.invalidate(matchesListProvider);
      ref.invalidate(announcementsListProvider);
      ref.invalidate(userNotificationsProvider);
      ref.invalidate(signedStorageUrlProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authStateProvider).value;
    final players = ref.watch(playersListProvider).value ?? const [];
    final pendingCount = ref.watch(pendingRequestsCountProvider);
    final upcomingCount = ref.watch(upcomingMatchesProvider).length;
    final completedCount = ref.watch(completedMatchesProvider).length;
    final recentAnnouncements =
        (ref.watch(announcementsListProvider).value ?? const [])
            .take(2)
            .toList();
    final unreadNotifs = ref.watch(unreadNotificationCountProvider);
    final theme = Theme.of(context);
    final jerseyNum = user?.jerseyNumber ?? AppConstants.superAdminJerseyNumber;

    return DashboardBackScope(
      onExitApp: widget.onExitApp,
      child: Scaffold(
        appBar: AppBar(
          title: Row(
            children: [
              const BeyondLogo(size: 34, showGoldBorder: true),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${AppConstants.appName} OPERATIONS',
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                      ),
                    ),
                    Text(
                      '${user?.displayName ?? AppConstants.superAdminName} • #${formatJerseyNumber(jerseyNum)}',
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.goldBright,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Notifications',
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const NotificationsScreen(),
                  ),
                );
              },
              icon: Badge(
                isLabelVisible: unreadNotifs > 0,
                label: Text('$unreadNotifs'),
                child: const Icon(Icons.notifications_outlined),
              ),
            ),
            IconButton(
              tooltip: 'Sign Out',
              onPressed: () => confirmAndSignOut(context, ref),
              icon: const Icon(Icons.logout_rounded),
            ),
          ],
        ),
        body: ResponsiveContent(
          maxWidth: 960,
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.md),
            children: [
              // Editorial Admin Header Strip
              Container(
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  color: AppColors.navyPrimary,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                  border: Border.all(
                    color: AppColors.goldPrimary.withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const StatusBadge(
                      label: 'Super Admin Dashboard',
                      color: AppColors.goldBright,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'Welcome, ${user?.displayName ?? AppConstants.superAdminName}',
                      style: theme.textTheme.headlineLarge?.copyWith(
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Manage squad access, matchday scoring, approvals, and club communications.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),

              // Adaptive KPI Strip (2 cols on compact phones, 4 cols on wider)
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 600 ? 4 : 2;
                  final tileWidth =
                      (constraints.maxWidth - (AppSpacing.sm * (cols - 1))) /
                          cols;
                  return Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      SizedBox(
                        width: tileWidth,
                        child: _KpiTile(
                          label: 'Squad Roster',
                          value: '${players.length}',
                          icon: Icons.groups_rounded,
                        ),
                      ),
                      SizedBox(
                        width: tileWidth,
                        child: _KpiTile(
                          label: 'Approvals',
                          value: '$pendingCount',
                          icon: Icons.pending_actions_rounded,
                          highlight: pendingCount > 0,
                        ),
                      ),
                      SizedBox(
                        width: tileWidth,
                        child: _KpiTile(
                          label: 'Upcoming',
                          value: '$upcomingCount',
                          icon: Icons.event_outlined,
                        ),
                      ),
                      SizedBox(
                        width: tileWidth,
                        child: _KpiTile(
                          label: 'Completed',
                          value: '$completedCount',
                          icon: Icons.emoji_events_outlined,
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: AppSpacing.md),

              // Quick Access Actions (5 core Admin workflows)
              Builder(
                builder: (context) {
                  final nextUpcoming = ref.watch(nextUpcomingMatchProvider);
                  final liveMatch = ref.watch(liveMatchesProvider).firstOrNull;
                  return Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      ActionChip(
                        avatar: const Icon(Icons.add_circle_outline, size: 18),
                        label: const Text('Schedule Match'),
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const CreateEditMatchScreen(),
                            ),
                          );
                        },
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.group_add_outlined, size: 18),
                        label: const Text('Manage Playing XI'),
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => nextUpcoming != null
                                  ? ManagePlayingXiScreen(match: nextUpcoming)
                                  : const MatchesScreen(),
                            ),
                          );
                        },
                      ),
                      ActionChip(
                        avatar: const Icon(
                          Icons.sports_cricket_outlined,
                          size: 18,
                        ),
                        label: const Text('Live Scoring'),
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => liveMatch != null
                                  ? LiveScoringScreen(match: liveMatch)
                                  : const MatchesScreen(),
                            ),
                          );
                        },
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.campaign_outlined, size: 18),
                        label: const Text('Post Update'),
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  const CreateEditAnnouncementScreen(),
                            ),
                          );
                        },
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: AppSpacing.lg),

              // Group 1: Squad Operations
              const EditorialSectionHeader(
                title: 'Squad Operations',
                subtitle: 'Roster provisioning, access control, and approvals',
              ),
              const SizedBox(height: AppSpacing.xs),
              EditorialSurfaceGroup(
                children: [
                  _OperationRow(
                    icon: Icons.person_add_alt_1_rounded,
                    title: 'Add Player',
                    subtitle: 'Register a new BEYOND 11 squad member',
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const AddPlayerScreen(),
                        ),
                      );
                    },
                  ),
                  _OperationRow(
                    icon: Icons.groups_outlined,
                    title: 'Squad Directory & Access',
                    subtitle: 'Edit player details or activate/deactivate access',
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => Scaffold(
                            appBar: AppBar(title: const Text('BEYOND 11 Squad')),
                            body: const PlayersDirectoryScreen(),
                          ),
                        ),
                      );
                    },
                  ),
                  _OperationRow(
                    icon: Icons.fact_check_outlined,
                    title: 'Profile Approval Requests',
                    subtitle: '$pendingCount pending request(s) awaiting review',
                    badgeCount: pendingCount,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              const ProfileApprovalRequestsScreen(),
                        ),
                      );
                    },
                  ),
                  _OperationRow(
                    icon: Icons.history_rounded,
                    title: 'Audit & Activity Log',
                    subtitle: 'Review player provisioning and access changes',
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const _AuditLogsScreen(),
                        ),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),

              // Group 2: Matchday & Scoring
              const EditorialSectionHeader(
                title: 'Matchday & Scoring',
                subtitle: 'Fixtures, live ball-by-ball scoring, and results',
              ),
              const SizedBox(height: AppSpacing.xs),
              EditorialSurfaceGroup(
                children: [
                  _OperationRow(
                    icon: Icons.sports_cricket_outlined,
                    title: 'Schedule Match',
                    subtitle: 'Create 10, 15, 20, 25, or custom-over fixture',
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const CreateEditMatchScreen(),
                        ),
                      );
                    },
                  ),
                  _OperationRow(
                    icon: Icons.scoreboard_outlined,
                    title: 'Matches & Live Scoring',
                    subtitle:
                        'Open live scoring, scorecards, and result management',
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const MatchesScreen(),
                        ),
                      );
                    },
                  ),
                  _OperationRow(
                    icon: Icons.bar_chart_rounded,
                    title: 'Team Statistics & Leaderboards',
                    subtitle: 'Review batting, bowling, and fielding rankings',
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              const StatisticsScreen(embedded: false),
                        ),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),

              // Group 3: Communications & Media
              const EditorialSectionHeader(
                title: 'Communications & Media',
                subtitle: 'Team announcements and gallery highlights',
              ),
              const SizedBox(height: AppSpacing.xs),
              EditorialSurfaceGroup(
                children: [
                  _OperationRow(
                    icon: Icons.campaign_outlined,
                    title: 'Post Announcement',
                    subtitle: 'Publish team updates and matchday notices',
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              const CreateEditAnnouncementScreen(),
                        ),
                      );
                    },
                  ),
                  _OperationRow(
                    icon: Icons.photo_library_outlined,
                    title: 'Team Gallery & Highlights',
                    subtitle: 'Upload and manage team photos and videos',
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const GalleryScreen(),
                        ),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),

              // Group 4: System & Storage
              const EditorialSectionHeader(
                title: 'System & Storage',
                subtitle: 'Cloud bucket usage and metadata monitoring',
              ),
              const SizedBox(height: AppSpacing.xs),
              EditorialSurfaceGroup(
                children: [
                  _OperationRow(
                    icon: Icons.cloud_queue_rounded,
                    title: 'Cloud Storage Usage',
                    subtitle:
                        'Monitor Supabase bucket usage across all 5 buckets',
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const StorageUsageScreen(),
                        ),
                      );
                    },
                  ),
                ],
              ),

              if (recentAnnouncements.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.lg),
                EditorialSectionHeader(
                  title: 'Recent Announcements',
                  actionLabel: 'Manage All',
                  onAction: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AnnouncementsScreen(),
                      ),
                    );
                  },
                ),
                const SizedBox(height: AppSpacing.xs),
                ...recentAnnouncements.map(
                  (a) => Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: AnnouncementCard(announcement: a),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AuditLogsScreen extends ConsumerWidget {
  const _AuditLogsScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logsAsync = ref.watch(auditLogsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Audit & Activity Log')),
      body: ResponsiveContent(
        maxWidth: 760,
        child: logsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => ErrorStateView(message: 'Error: $err'),
          data: (logs) {
            if (logs.isEmpty) {
              return const EmptyStateView(
                icon: Icons.history_rounded,
                title: 'No Audit Entries Yet',
                message:
                    'Admin actions like player provisioning, edits, and access changes will appear here.',
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.all(AppSpacing.md),
              itemCount: logs.length,
              separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.xs),
              itemBuilder: (context, index) {
                final log = logs[index];
                final targetName =
                    log.newValues?['targetName'] as String? ??
                    log.targetPlayerId ??
                    'Record';
                final details = log.newValues?['details'] as String?;
                return EditorialSurfaceGroup(
                  children: [
                    ListTile(
                      leading: const Icon(
                        Icons.verified_user_outlined,
                        color: AppColors.goldPrimary,
                      ),
                      title: Text(
                        '${log.action} • $targetName',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        'Actor: ${log.actorUid}'
                        '${details != null ? ' — $details' : ''}',
                      ),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.label,
    required this.value,
    required this.icon,
    this.highlight = false,
  });

  final String label;
  final String value;
  final IconData icon;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final borderColor = highlight
        ? AppColors.goldPrimary
        : (isDark ? AppColors.darkBorder : AppColors.lightBorder);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: borderColor, width: highlight ? 1.5 : 1),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            size: 20,
            color: highlight
                ? AppColors.goldPrimary
                : (isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: highlight ? AppColors.goldPrimary : null,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OperationRow extends StatelessWidget {
  const _OperationRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.badgeCount = 0,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      minTileHeight: 60,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xxs,
      ),
      leading: Icon(icon, color: AppColors.goldPrimary),
      title: Text(
        title,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Text(
        subtitle,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (badgeCount > 0)
            Container(
              margin: const EdgeInsets.only(right: 6),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.goldPrimary,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$badgeCount',
                style: const TextStyle(
                  color: AppColors.navyDeep,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ),
          const Icon(Icons.chevron_right_rounded),
        ],
      ),
      onTap: onTap,
    );
  }
}
