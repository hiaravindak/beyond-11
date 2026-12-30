import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/beyond_logo.dart';
import '../../../../core/widgets/editorial_components.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../announcements/presentation/providers/announcement_providers.dart';
import '../../../announcements/presentation/screens/announcements_screen.dart';
import '../../../announcements/presentation/widgets/announcement_card.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../auth/presentation/screens/change_password_screen.dart';
import '../../../matches/presentation/providers/match_providers.dart';
import '../../../matches/presentation/screens/match_detail_screen.dart';
import '../../../matches/presentation/widgets/match_card.dart';
import '../../../players/presentation/providers/player_providers.dart';
import '../../../statistics/domain/leaderboard_engine.dart';
import '../../../statistics/presentation/providers/statistics_providers.dart';

class PlayerHomeTab extends ConsumerWidget {
  const PlayerHomeTab({
    super.key,
    required this.onNavigateTab,
  });

  final void Function(int tabIndex) onNavigateTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateProvider).value;
    final currentPlayer = ref.watch(currentPlayerProfileProvider).value;
    final myCareerStats = currentPlayer != null
        ? ref.watch(playerCareerStatsProvider(currentPlayer.id))
        : null;
    final matchesAsync = ref.watch(matchesListProvider);
    final announcementsAsync = ref.watch(announcementsListProvider);
    final liveMatch = ref.watch(liveMatchesProvider).firstOrNull;
    final nextMatch = ref.watch(nextUpcomingMatchProvider);
    final latestAnnouncement = ref.watch(latestAnnouncementProvider);
    final latestResult = ref.watch(latestCompletedMatchProvider);
    final topRunScorer = ref
        .watch(leaderboardEntriesProvider(LeaderboardCategory.highestRuns))
        .firstOrNull;
    final topWicketTaker = ref
        .watch(leaderboardEntriesProvider(LeaderboardCategory.mostWickets))
        .firstOrNull;
    final theme = Theme.of(context);

    final isInitialLoading =
        matchesAsync.isLoading || announcementsAsync.isLoading;

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        if (isInitialLoading) const LinearProgressIndicator(),

        if (user?.mustChangePassword ?? false) ...[
          EditorialNoticeBanner(
            message:
                'First-login reminder: update your default password for security.',
            icon: Icons.lock_reset_rounded,
            actionLabel: 'Update',
            onAction: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      const ChangePasswordScreen(isFirstLogin: true),
                ),
              );
            },
          ),
          const SizedBox(height: AppSpacing.sm),
        ],

        // Athletic Identity & Form Strip
        Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: AppColors.navyPrimary,
            borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
            border: Border.all(
              color: AppColors.goldPrimary.withValues(alpha: 0.35),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const BeyondLogo(size: 52),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'BEYOND 11 • PLAYER PORTAL',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.goldBright,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.1,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          user?.displayName ?? 'Player',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.headlineLarge?.copyWith(
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (user?.jerseyNumber != null)
                    JerseyBadge(jerseyNumber: user!.jerseyNumber!),
                ],
              ),
              if (myCareerStats != null) ...[
                const SizedBox(height: AppSpacing.md),
                const Divider(color: Colors.white12),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _HeaderStat(
                      label: 'MAT',
                      value: '${myCareerStats.matchesPlayed}',
                    ),
                    _HeaderStat(
                      label: 'RUNS',
                      value: '${myCareerStats.totalRuns}',
                    ),
                    _HeaderStat(
                      label: 'WKTS',
                      value: '${myCareerStats.totalWickets}',
                    ),
                    _HeaderStat(
                      label: 'CT',
                      value: '${myCareerStats.catches}',
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // Quick Actions Strip (Player-focused)
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            ActionChip(
              avatar: const Icon(Icons.event_outlined, size: 18),
              label: const Text('Upcoming Match'),
              onPressed: () {
                if (nextMatch != null) {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => MatchDetailScreen(matchId: nextMatch.id),
                    ),
                  );
                } else {
                  onNavigateTab(2);
                }
              },
            ),
            ActionChip(
              avatar: const Icon(Icons.scoreboard_outlined, size: 18),
              label: const Text('Team Scorecard'),
              onPressed: () => onNavigateTab(2),
            ),
            ActionChip(
              avatar: const Icon(Icons.person_outline, size: 18),
              label: const Text('My Performance'),
              onPressed: () => onNavigateTab(4),
            ),
            ActionChip(
              avatar: const Icon(Icons.campaign_outlined, size: 18),
              label: const Text('Announcements'),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AnnouncementsScreen(),
                  ),
                );
              },
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),

        // Live Match Spotlight (if a match is live)
        if (liveMatch != null) ...[
          EditorialSectionHeader(
            title: 'Live Match Centre',
            actionLabel: 'Open',
            onAction: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => MatchDetailScreen(matchId: liveMatch.id),
                ),
              );
            },
          ),
          const SizedBox(height: AppSpacing.xs),
          MatchCard(
            match: liveMatch,
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => MatchDetailScreen(matchId: liveMatch.id),
                ),
              );
            },
          ),
          const SizedBox(height: AppSpacing.lg),
        ],

        // Next Upcoming Match
        EditorialSectionHeader(
          title: 'Next Upcoming Match',
          actionLabel: 'All Matches',
          onAction: () => onNavigateTab(2),
        ),
        const SizedBox(height: AppSpacing.xs),
        if (nextMatch != null)
          MatchCard(
            match: nextMatch,
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => MatchDetailScreen(matchId: nextMatch.id),
                ),
              );
            },
          )
        else
          EditorialSurfaceGroup(
            children: const [
              Padding(
                padding: EdgeInsets.all(AppSpacing.md),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('No upcoming matches scheduled yet.'),
                ),
              ),
            ],
          ),
        const SizedBox(height: AppSpacing.lg),

        // Team Leaders Snapshot
        if (topRunScorer != null || topWicketTaker != null) ...[
          EditorialSectionHeader(
            title: 'Team Leaders',
            actionLabel: 'Leaderboards',
            onAction: () => onNavigateTab(3),
          ),
          const SizedBox(height: AppSpacing.xs),
          EditorialSurfaceGroup(
            children: [
              if (topRunScorer != null)
                ListTile(
                  dense: true,
                  leading: const Icon(
                    Icons.sports_cricket_outlined,
                    color: AppColors.goldPrimary,
                    size: 20,
                  ),
                  title: const Text('Top Run Scorer'),
                  trailing: Text(
                    '${topRunScorer.stats.player.displayName} • ${topRunScorer.displayValue}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              if (topWicketTaker != null)
                ListTile(
                  dense: true,
                  leading: const Icon(
                    Icons.bolt_rounded,
                    color: AppColors.goldPrimary,
                    size: 20,
                  ),
                  title: const Text('Top Wicket Taker'),
                  trailing: Text(
                    '${topWicketTaker.stats.player.displayName} • ${topWicketTaker.displayValue} wkts',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
        ],

        // Latest Announcement
        EditorialSectionHeader(
          title: 'Latest Announcement',
          actionLabel: 'View All',
          onAction: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const AnnouncementsScreen(),
              ),
            );
          },
        ),
        const SizedBox(height: AppSpacing.xs),
        if (latestAnnouncement != null)
          AnnouncementCard(
            announcement: latestAnnouncement,
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AnnouncementsScreen(),
                ),
              );
            },
          )
        else
          EditorialSurfaceGroup(
            children: const [
              Padding(
                padding: EdgeInsets.all(AppSpacing.md),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('No active announcements right now.'),
                ),
              ),
            ],
          ),
        const SizedBox(height: AppSpacing.lg),

        // Previous Match Result
        EditorialSectionHeader(
          title: 'Previous Match Result',
          actionLabel: 'History',
          onAction: () => onNavigateTab(2),
        ),
        const SizedBox(height: AppSpacing.xs),
        if (latestResult != null)
          MatchCard(
            match: latestResult,
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => MatchDetailScreen(matchId: latestResult.id),
                ),
              );
            },
          )
        else
          EditorialSurfaceGroup(
            children: const [
              Padding(
                padding: EdgeInsets.all(AppSpacing.md),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('No completed match results yet.'),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _HeaderStat extends StatelessWidget {
  const _HeaderStat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: AppColors.goldBright,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 19,
            fontWeight: FontWeight.w800,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
