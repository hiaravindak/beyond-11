import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/widgets/editorial_components.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../performance_cards/presentation/screens/match_performance_cards_screen.dart';
import '../../../players/presentation/providers/player_providers.dart';
import '../../../scoring/presentation/screens/live_scoring_screen.dart';
import '../../../scoring/presentation/screens/match_scorecard_screen.dart';
import '../../../scoring/presentation/widgets/scoring_celebration_overlay.dart';
import '../../domain/cricket_match.dart';
import '../providers/match_providers.dart';
import 'create_edit_match_screen.dart';
import 'manage_playing_xi_screen.dart';

class MatchDetailScreen extends ConsumerWidget {
  const MatchDetailScreen({super.key, required this.matchId});

  final String matchId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final matchAsync = ref.watch(matchDetailProvider(matchId));
    final allPlayers = ref.watch(playersListProvider).value ?? const [];
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Match Details')),
      body: matchAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => ErrorStateView(message: 'Error: $err'),
        data: (match) {
          if (match == null) {
            return const EmptyStateView(
              icon: Icons.sports_cricket_outlined,
              title: 'Match Not Found',
              message: 'This fixture may have been removed.',
            );
          }

          final user = ref.watch(authStateProvider).value;
          final isAdmin = user?.role.isSuperAdmin ?? false;
          final canScore = match.canScore(user);
          final countdown = match.status == MatchStatus.upcoming
              ? formatMatchCountdown(match.matchDate, DateTime.now())
              : null;
          final byId = {for (final p in allPlayers) p.id: p};
          final isClosed = match.status == MatchStatus.cancelled ||
              match.status == MatchStatus.abandoned;

          return LiveScoringCelebrationLayer(
            matchId: match.id,
            enabled: match.status == MatchStatus.live,
            child: ResponsiveContent(
              maxWidth: 860,
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.md),
                children: [
                // 1. Match Status & Score Header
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
                      Row(
                        children: [
                          StatusBadge(
                            label: '${match.status.label} • ${match.overs} Ov',
                            color: AppColors.goldBright,
                          ),
                          if (match.isSampleData) ...[
                            const SizedBox(width: 8),
                            const StatusBadge(
                              label: 'Sample',
                              color: AppColors.info,
                            ),
                          ],
                          const Spacer(),
                          if (countdown != null)
                            Text(
                              countdown,
                              style: const TextStyle(
                                color: AppColors.goldBright,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        '${AppConstants.appName} vs ${match.opponent}',
                        style: theme.textTheme.headlineLarge?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        match.title,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: Colors.white70,
                        ),
                      ),
                      if (match.resultSummary != null &&
                          match.resultSummary!.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          match.resultSummary!,
                          style: const TextStyle(
                            color: AppColors.goldBright,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                      if (match.playerOfTheMatchName != null &&
                          match.playerOfTheMatchName!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Player of the Match: ${match.playerOfTheMatchName}',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),

                // 2. Primary Action (State-driven)
                if (!isClosed) ...[
                  if (canScore && match.status == MatchStatus.upcoming) ...[
                    FilledButton.icon(
                      onPressed: () {
                        if (isAdmin) {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => ManagePlayingXiScreen(
                                match: match,
                                isMatchStartFlow: true,
                              ),
                            ),
                          );
                        } else {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => LiveScoringScreen(match: match),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Start Match (Review XI)'),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    if (isAdmin) ...[
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  ManagePlayingXiScreen(match: match),
                            ),
                          );
                        },
                        icon: const Icon(Icons.group_add_outlined),
                        label: Text(
                          'Manage Playing XI (${match.playingXiIds.length}/11)',
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                  ] else if (canScore && match.status == MatchStatus.live) ...[
                    FilledButton.icon(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => LiveScoringScreen(match: match),
                          ),
                        );
                      },
                      icon: const Icon(Icons.sports_cricket_rounded),
                      label: const Text('Open Live Scoring'),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ] else if (match.status == MatchStatus.completed) ...[
                    FilledButton.icon(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => MatchScorecardScreen(match: match),
                          ),
                        );
                      },
                      icon: const Icon(Icons.picture_as_pdf_outlined),
                      label: const Text('Download Scorecard'),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => MatchScorecardScreen(match: match),
                        ),
                      );
                    },
                    icon: const Icon(Icons.scoreboard_outlined),
                    label: const Text('View Match Scorecard'),
                  ),
                  if (match.status == MatchStatus.completed) ...[
                    const SizedBox(height: AppSpacing.sm),
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                MatchPerformanceCardsScreen(match: match),
                          ),
                        );
                      },
                      icon: const Icon(Icons.auto_awesome_outlined),
                      label: const Text('Performance Cards (1080×1350)'),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                ],

                // 3. Playing XI & Team Information
                EditorialSectionHeader(
                  title: 'Playing XI (${match.playingXiIds.length}/11)',
                  actionLabel: isAdmin && match.status == MatchStatus.upcoming
                      ? 'Edit XI'
                      : null,
                  onAction: isAdmin && match.status == MatchStatus.upcoming
                      ? () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  ManagePlayingXiScreen(match: match),
                            ),
                          );
                        }
                      : null,
                ),
                const SizedBox(height: AppSpacing.xs),
                if (isAdmin &&
                    match.status == MatchStatus.upcoming &&
                    !match.hasValidPlayingXi) ...[
                  EditorialNoticeBanner(
                    message:
                        'Playing XI requires 11 players (${match.playingXiIds.length}/11 selected) before match start.',
                    icon: Icons.warning_amber_rounded,
                    color: AppColors.warning,
                    actionLabel: 'Complete XI',
                    onAction: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ManagePlayingXiScreen(match: match),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                if (match.playingXiIds.isEmpty)
                  EditorialSurfaceGroup(
                    children: const [
                      Padding(
                        padding: EdgeInsets.all(AppSpacing.md),
                        child: Text('Playing XI has not been announced yet.'),
                      ),
                    ],
                  )
                else
                  EditorialSurfaceGroup(
                    children: [
                      for (var i = 0; i < match.playingXiIds.length; i++)
                        Builder(
                          builder: (context) {
                            final id = match.playingXiIds[i];
                            final p = byId[id];
                            final roles = <String>[
                              if (match.captainId == id) 'C',
                              if (match.wicketkeeperId == id) 'WK',
                            ];
                            return ListTile(
                              dense: true,
                              leading: Text(
                                '${i + 1}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.goldPrimary,
                                ),
                              ),
                              title: Text(
                                p?.displayName ?? id,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: p != null
                                  ? Text(
                                      '#${p.formattedJerseyNumber} • ${p.primaryRole}',
                                    )
                                  : null,
                              trailing: roles.isEmpty
                                  ? null
                                  : StatusBadge(
                                      label: roles.join(' / '),
                                      color: AppColors.goldPrimary,
                                    ),
                            );
                          },
                        ),
                    ],
                  ),

                if (match.substituteIds.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Substitutes (${match.substituteIds.length})',
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: match.substituteIds.map((id) {
                      final p = byId[id];
                      final label = p != null
                          ? '${p.displayName} (#${p.formattedJerseyNumber})'
                          : id;
                      return Chip(
                        label:
                            Text(label, style: const TextStyle(fontSize: 12)),
                      );
                    }).toList(),
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),

                // 4. Match Details & Toss
                const EditorialSectionHeader(title: 'Fixture Information'),
                const SizedBox(height: AppSpacing.xs),
                EditorialSurfaceGroup(
                  children: [
                    _DetailRow(
                      'Date & Time',
                      DateFormat('EEE, dd MMM yyyy • hh:mm a')
                          .format(match.matchDate),
                    ),
                    _DetailRow('Venue', match.venue),
                    _DetailRow('Format', match.format.label),
                    _DetailRow('Overs', '${match.overs}'),
                    if (match.tossWinner != null)
                      _DetailRow(
                        'Toss',
                        '${match.tossWinner} (${match.tossDecision ?? 'elected'})',
                      ),
                    _DetailRow(
                      'Assigned Scorer',
                      match.assignedScorerId != null
                          ? (byId[match.assignedScorerId]?.displayName ??
                              match.assignedScorerId!)
                          : 'Super Admin Only',
                    ),
                    if (match.backupScorerId != null)
                      _DetailRow(
                        'Backup Scorer',
                        byId[match.backupScorerId]?.displayName ??
                            match.backupScorerId!,
                      ),
                    if (match.matchNotes != null &&
                        match.matchNotes!.isNotEmpty)
                      _DetailRow('Match Notes', match.matchNotes!),
                  ],
                ),

                if (match.opponentPlayers.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.lg),
                  EditorialSectionHeader(
                    title:
                        '${match.opponent} Squad (${match.opponentPlayers.length})',
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: match.opponentPlayers.map((name) {
                      final tags = <String>[
                        if (match.opponentCaptain == name) 'C',
                        if (match.opponentWicketkeeper == name) 'WK',
                      ];
                      return Chip(
                        label: Text(
                          tags.isEmpty ? name : '$name (${tags.join('/')})',
                          style: const TextStyle(fontSize: 12),
                        ),
                      );
                    }).toList(),
                  ),
                ],

                // 5. Secondary Admin Actions
                if (isAdmin &&
                    match.status != MatchStatus.completed &&
                    !isClosed) ...[
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    CreateEditMatchScreen(existing: match),
                              ),
                            );
                          },
                          icon: const Icon(Icons.edit_outlined),
                          label: const Text('Edit Match'),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final confirm = await showBeyondConfirmDialog(
                              context,
                              title: 'Cancel Match?',
                              message:
                                  'Mark BEYOND 11 vs ${match.opponent} as cancelled?',
                              cancelLabel: 'Keep',
                              confirmLabel: 'Cancel Match',
                              isDestructive: true,
                            );
                            if (confirm) {
                              await ref
                                  .read(matchControllerProvider.notifier)
                                  .cancelMatch(match.id);
                            }
                          },
                          icon: const Icon(
                            Icons.cancel_outlined,
                            color: AppColors.error,
                          ),
                          label: const Text(
                            'Cancel Match',
                            style: TextStyle(color: AppColors.error),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
            ),
          );
        },
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 10,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
          ),
          const SizedBox(width: AppSpacing.sm),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
