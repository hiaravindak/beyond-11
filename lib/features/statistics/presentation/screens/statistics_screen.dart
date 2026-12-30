import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/beyond_illustrations.dart';
import '../../../../core/widgets/editorial_components.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../matches/domain/cricket_match.dart';
import '../../../matches/presentation/providers/match_providers.dart';
import '../../../players/presentation/screens/player_detail_screen.dart';
import '../../../players/presentation/widgets/player_avatar.dart';
import '../../domain/leaderboard_engine.dart';
import '../providers/statistics_providers.dart';

class StatisticsScreen extends ConsumerStatefulWidget {
  const StatisticsScreen({super.key, this.embedded = true});

  final bool embedded;

  @override
  ConsumerState<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends ConsumerState<StatisticsScreen> {
  LeaderboardCategory _selectedCategory = LeaderboardCategory.highestRuns;

  @override
  Widget build(BuildContext context) {
    final seasons = ref.watch(availableSeasonsProvider);
    final selectedSeason = ref.watch(seasonFilterProvider);
    final selectedFormat = ref.watch(formatFilterProvider);
    final entries = ref.watch(leaderboardEntriesProvider(_selectedCategory));
    final theme = Theme.of(context);

    final body = ResponsiveContent(
      maxWidth: 880,
      child: Column(
        children: [
        // Season & Format Filters
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.xs,
          ),
          child: Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<int?>(
                  initialValue: selectedSeason,
                  decoration: const InputDecoration(
                    labelText: 'Season',
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('All Seasons'),
                    ),
                    ...seasons.map(
                      (y) => DropdownMenuItem<int?>(
                        value: y,
                        child: Text('$y'),
                      ),
                    ),
                  ],
                  onChanged: (v) =>
                      ref.read(seasonFilterProvider.notifier).setSeason(v),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: DropdownButtonFormField<MatchFormat?>(
                  initialValue: selectedFormat,
                  decoration: const InputDecoration(
                    labelText: 'Format',
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem<MatchFormat?>(
                      value: null,
                      child: Text('All Formats'),
                    ),
                    ...MatchFormat.values.map(
                      (f) => DropdownMenuItem<MatchFormat?>(
                        value: f,
                        child: Text(f.label),
                      ),
                    ),
                  ],
                  onChanged: (v) =>
                      ref.read(formatFilterProvider.notifier).setFormat(v),
                ),
              ),
            ],
          ),
        ),

        // Leaderboard Category Chips
        SizedBox(
          height: 46,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            itemCount: LeaderboardCategory.values.length,
            separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.xs),
            itemBuilder: (context, index) {
              final cat = LeaderboardCategory.values[index];
              return ChoiceChip(
                label: Text(cat.title),
                selected: cat == _selectedCategory,
                onSelected: (_) => setState(() => _selectedCategory = cat),
              );
            },
          ),
        ),

        // Qualification Criteria Banner
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          child: Column(
            children: [
              if ((ref.watch(matchesListProvider).value ?? const [])
                  .any((m) => m.isSampleData)) ...[
                const EditorialNoticeBanner(
                  message:
                      'Includes clearly labelled sample demonstration matches.',
                  icon: Icons.science_outlined,
                  color: AppColors.info,
                ),
                const SizedBox(height: AppSpacing.xs),
              ],
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.goldPrimary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                ),
                child: Text(
                  'Qualification: ${_selectedCategory.qualificationNote}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: AppColors.goldPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),

        // Ranked List
        Expanded(
          child: entries.isEmpty
              ? const EmptyStateView(
                  icon: Icons.bar_chart_rounded,
                  illustration: BeyondIllustrationType.stats,
                  title: 'No Qualified Rankings Yet',
                  message:
                      'Complete and publish matches to populate leaderboards.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  itemCount: entries.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.sm),
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    final rank = index + 1;
                    final rankColor = switch (rank) {
                      1 => AppColors.goldPrimary,
                      2 => const Color(0xFF94A3B8),
                      3 => const Color(0xFFB45309),
                      _ => AppColors.navySurface,
                    };

                    return Card(
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        leading: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 28,
                              height: 28,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: rankColor.withValues(alpha: 0.16),
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                '$rank',
                                style: TextStyle(
                                  color: rank <= 3
                                      ? rankColor
                                      : AppColors.lightTextSecondary,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            PlayerAvatar(
                              name: entry.stats.player.displayName,
                              photoUrl: entry.stats.player.photoUrl,
                              jerseyNumber: entry.stats.player.jerseyNumber,
                              size: 42,
                            ),
                          ],
                        ),
                        title: Text(
                          entry.stats.player.displayName,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(entry.subtitle),
                        trailing: Text(
                          entry.displayValue,
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: AppColors.goldPrimary,
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => PlayerDetailScreen(
                                playerId: entry.stats.player.id,
                              ),
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),
        ),
      ],
      ),
    );

    if (widget.embedded) return body;

    return Scaffold(
      appBar: AppBar(title: const Text('BEYOND 11 Leaderboards')),
      body: body,
    );
  }
}
