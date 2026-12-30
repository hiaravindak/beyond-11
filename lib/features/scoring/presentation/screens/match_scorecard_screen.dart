import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/beyond_logo.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../matches/domain/cricket_match.dart';
import '../../data/scorecard_pdf_service.dart';
import '../../data/scoring_repository.dart';
import '../../domain/delivery_event.dart';
import '../../domain/innings_state.dart';
import '../../domain/scoring_engine.dart';
import '../providers/scoring_providers.dart';

class MatchScorecardScreen extends ConsumerStatefulWidget {
  const MatchScorecardScreen({super.key, required this.match});

  final CricketMatch match;

  @override
  ConsumerState<MatchScorecardScreen> createState() =>
      _MatchScorecardScreenState();
}

class _MatchScorecardScreenState extends ConsumerState<MatchScorecardScreen> {
  bool _isExporting = false;

  Future<void> _downloadScorecard({
    required InningsComputedState inn1,
    required List<DeliveryEvent> inn1Events,
    InningsComputedState? inn2,
    required List<DeliveryEvent> inn2Events,
  }) async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final file = await ScorecardPdfService.exportAndShare(
        match: widget.match,
        firstInnings: inn1,
        firstInningsEvents: inn1Events,
        secondInnings: inn2,
        secondInningsEvents: inn2Events,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Scorecard saved: ${file.uri.pathSegments.last}',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final match = widget.match;
    final scoringState = ref.watch(matchScoringProvider(match.id));
    final configs =
        ref.watch(inningsConfigsProvider(match.id)).value ?? const [];

    final inn1Config =
        configs.where((c) => c.inningsNumber == 1).firstOrNull ??
            InningsConfig(
              matchId: match.id,
              inningsNumber: 1,
              battingTeamName: AppConstants.appName,
              bowlingTeamName: match.opponent,
              maxOvers: match.overs,
            );
    final inn2Config = configs.where((c) => c.inningsNumber == 2).firstOrNull;

    final inn1Events =
        scoringState.events.where((e) => e.inningsNumber == 1).toList();
    final inn1 = ScoringEngine.computeInnings(
      inningsNumber: 1,
      battingTeamName: inn1Config.battingTeamName,
      bowlingTeamName: inn1Config.bowlingTeamName,
      maxOvers: inn1Config.maxOvers,
      events: inn1Events,
      isDeclared: inn1Config.isDeclared,
    );

    final inn2Events =
        scoringState.events.where((e) => e.inningsNumber == 2).toList();
    final inn2 = inn2Config != null
        ? ScoringEngine.computeInnings(
            inningsNumber: 2,
            battingTeamName: inn2Config.battingTeamName,
            bowlingTeamName: inn2Config.bowlingTeamName,
            maxOvers: inn2Config.maxOvers,
            events: inn2Events,
            target: inn2Config.target ?? (inn1.totalRuns + 1),
            isDeclared: inn2Config.isDeclared,
          )
        : null;

    return DefaultTabController(
      length: inn2 != null ? 2 : 1,
      child: Scaffold(
        appBar: AppBar(
          title: Text('${AppConstants.appName} vs ${match.opponent}'),
          actions: [
            IconButton(
              tooltip: 'Download Scorecard',
              onPressed: _isExporting
                  ? null
                  : () => _downloadScorecard(
                        inn1: inn1,
                        inn1Events: inn1Events,
                        inn2: inn2,
                        inn2Events: inn2Events,
                      ),
              icon: _isExporting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.picture_as_pdf_outlined),
            ),
          ],
          bottom: TabBar(
            labelColor: AppColors.goldBright,
            unselectedLabelColor: Colors.white70,
            indicatorColor: AppColors.goldPrimary,
            tabs: [
              Tab(
                text:
                    '${inn1.battingTeamName} (${inn1.totalRuns}/${inn1.wickets})',
              ),
              if (inn2 != null)
                Tab(
                  text:
                      '${inn2.battingTeamName} (${inn2.totalRuns}/${inn2.wickets})',
                ),
            ],
          ),
        ),
        body: ResponsiveContent(
          maxWidth: 880,
          child: TabBarView(
            children: [
              _InningsScorecardView(
                match: match,
                innings: inn1,
                events: inn1Events,
              ),
              if (inn2 != null)
                _InningsScorecardView(
                  match: match,
                  innings: inn2,
                  events: inn2Events,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InningsScorecardView extends StatelessWidget {
  const _InningsScorecardView({
    required this.match,
    required this.innings,
    required this.events,
  });

  final CricketMatch match;
  final InningsComputedState innings;
  final List<DeliveryEvent> events;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        // Branded Summary Banner
        Card(
          color: AppColors.navyPrimary,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              children: [
                const BeyondLogo(size: 48),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${innings.battingTeamName} • ${innings.totalRuns}/${innings.wickets}',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        'Overs: ${innings.oversString} / ${innings.maxOvers} • CRR: ${innings.currentRunRate.toStringAsFixed(2)}',
                        style: const TextStyle(color: AppColors.goldBright),
                      ),
                      if (match.resultSummary != null &&
                          match.resultSummary!.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            match.resultSummary!,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      if (match.playerOfTheMatchName != null &&
                          match.playerOfTheMatchName!.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            'Player of the Match: ${match.playerOfTheMatchName}',
                            style: const TextStyle(
                              color: AppColors.goldBright,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // Batting Table
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Batting', style: theme.textTheme.titleMedium),
                const Divider(),
                if (innings.batters.isEmpty)
                  const Text('No batting records yet.')
                else
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      columnSpacing: 18,
                      columns: const [
                        DataColumn(label: Text('Batter')),
                        DataColumn(label: Text('R'), numeric: true),
                        DataColumn(label: Text('B'), numeric: true),
                        DataColumn(label: Text('4s'), numeric: true),
                        DataColumn(label: Text('6s'), numeric: true),
                        DataColumn(label: Text('SR'), numeric: true),
                      ],
                      rows: innings.batters.map((b) {
                        return DataRow(
                          cells: [
                            DataCell(
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    b.playerName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    b.dismissalText,
                                    style: theme.textTheme.labelSmall,
                                  ),
                                ],
                              ),
                            ),
                            DataCell(Text('${b.runs}')),
                            DataCell(Text('${b.balls}')),
                            DataCell(Text('${b.fours}')),
                            DataCell(Text('${b.sixes}')),
                            DataCell(Text(b.strikeRate.toStringAsFixed(1))),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
                const Divider(),
                Text(
                  'Extras: ${innings.extras.total} (W ${innings.extras.wides}, NB ${innings.extras.noBalls}, B ${innings.extras.byes}, LB ${innings.extras.legByes})',
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // Fall of Wickets
        if (innings.fallOfWickets.isNotEmpty) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Fall of Wickets', style: theme.textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: innings.fallOfWickets.map((fow) {
                      return Chip(
                        label: Text(
                          '${fow.wicketNumber}-${fow.score} (${fow.batterName}, ${fow.overString})',
                          style: const TextStyle(fontSize: 12),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],

        // Bowling Table
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Bowling', style: theme.textTheme.titleMedium),
                const Divider(),
                if (innings.bowlers.isEmpty)
                  const Text('No bowling records yet.')
                else
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      columnSpacing: 20,
                      columns: const [
                        DataColumn(label: Text('Bowler')),
                        DataColumn(label: Text('O'), numeric: true),
                        DataColumn(label: Text('M'), numeric: true),
                        DataColumn(label: Text('R'), numeric: true),
                        DataColumn(label: Text('W'), numeric: true),
                        DataColumn(label: Text('Econ'), numeric: true),
                      ],
                      rows: innings.bowlers.map((b) {
                        return DataRow(
                          cells: [
                            DataCell(
                              Text(
                                b.playerName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            DataCell(Text(b.oversString)),
                            DataCell(Text('${b.maidens}')),
                            DataCell(Text('${b.runsConceded}')),
                            DataCell(Text('${b.wickets}')),
                            DataCell(Text(b.economyRate.toStringAsFixed(2))),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // Partnerships
        if (events.isNotEmpty) ...[
          _PartnershipsCard(events: events),
          const SizedBox(height: AppSpacing.md),
          _OverByOverCard(events: events),
        ],
      ],
    );
  }
}

class _PartnershipsCard extends StatelessWidget {
  const _PartnershipsCard({required this.events});
  final List<DeliveryEvent> events;

  @override
  Widget build(BuildContext context) {
    final sorted = List<DeliveryEvent>.from(events)
      ..sort((a, b) => a.sequenceNumber.compareTo(b.sequenceNumber));

    final partnerships = <({String batters, int runs, int balls})>[];
    var currentRuns = 0;
    var currentBalls = 0;
    var pair = <String>{};

    for (final e in sorted) {
      pair.add(e.strikerName);
      pair.add(e.nonStrikerName);
      currentRuns += e.totalRunsOnBall;
      if (e.isLegalDelivery) currentBalls += 1;

      if (e.isWicket) {
        partnerships.add((
          batters: pair.join(' & '),
          runs: currentRuns,
          balls: currentBalls,
        ));
        currentRuns = 0;
        currentBalls = 0;
        pair = <String>{};
      }
    }
    if (pair.isNotEmpty && (currentRuns > 0 || currentBalls > 0)) {
      partnerships.add((
        batters: '${pair.join(' & ')}*',
        runs: currentRuns,
        balls: currentBalls,
      ));
    }

    if (partnerships.isEmpty) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Partnerships',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const Divider(),
            ...partnerships.map(
              (p) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        p.batters,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      '${p.runs} (${p.balls})',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OverByOverCard extends StatelessWidget {
  const _OverByOverCard({required this.events});
  final List<DeliveryEvent> events;

  @override
  Widget build(BuildContext context) {
    final sorted = List<DeliveryEvent>.from(events)
      ..sort((a, b) => a.sequenceNumber.compareTo(b.sequenceNumber));

    final overs = <({int overNum, String bowler, List<String> balls, int runs})>[];
    var overNum = 1;
    var legalInOver = 0;
    var overRuns = 0;
    var overBalls = <String>[];
    var bowlerName = '';

    for (final e in sorted) {
      bowlerName = e.bowlerName;
      overRuns += e.totalRunsOnBall;
      overBalls.add(e.shortBadge);
      if (e.isLegalDelivery) legalInOver += 1;

      if (legalInOver == 6) {
        overs.add((
          overNum: overNum,
          bowler: bowlerName,
          balls: overBalls,
          runs: overRuns,
        ));
        overNum += 1;
        legalInOver = 0;
        overRuns = 0;
        overBalls = <String>[];
      }
    }
    if (overBalls.isNotEmpty) {
      overs.add((
        overNum: overNum,
        bowler: bowlerName,
        balls: overBalls,
        runs: overRuns,
      ));
    }

    if (overs.isEmpty) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Over-by-Over',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const Divider(),
            ...overs.reversed.map(
              (o) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Over ${o.overNum} • ${o.bowler}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          '${o.runs} runs',
                          style: const TextStyle(
                            color: AppColors.goldPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: o.balls
                          .map(
                            (b) => Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: b == 'W'
                                    ? AppColors.error.withValues(alpha: 0.14)
                                    : AppColors.goldPrimary
                                        .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                b,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: b == 'W' ? AppColors.error : null,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
