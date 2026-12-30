import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/beyond_illustrations.dart';
import '../../../../core/widgets/editorial_components.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../domain/cricket_match.dart';
import '../providers/match_providers.dart';
import '../widgets/match_card.dart';
import 'create_edit_match_screen.dart';
import 'match_detail_screen.dart';

class MatchesScreen extends ConsumerWidget {
  const MatchesScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateProvider).value;
    final isAdmin = user?.role.isSuperAdmin ?? false;
    final upcoming = ref.watch(upcomingMatchesProvider);
    final live = ref.watch(liveMatchesProvider);
    final completed = ref.watch(completedMatchesProvider);
    final cancelled = ref.watch(cancelledMatchesProvider);

    final content = DefaultTabController(
      length: 4,
      child: Column(
        children: [
          Container(
            color: AppColors.navyPrimary,
            child: const TabBar(
              labelColor: AppColors.goldBright,
              unselectedLabelColor: Colors.white70,
              indicatorColor: AppColors.goldPrimary,
              isScrollable: true,
              tabs: [
                Tab(text: 'Upcoming'),
                Tab(text: 'Live'),
                Tab(text: 'Completed'),
                Tab(text: 'Cancelled'),
              ],
            ),
          ),
          Expanded(
            child: ResponsiveContent(
              maxWidth: 960,
              child: TabBarView(
                children: [
                  _MatchList(
                    matches: upcoming,
                    emptyTitle: 'No Upcoming Matches',
                    emptyMessage: 'Scheduled fixtures will appear here.',
                  ),
                  _MatchList(
                    matches: live,
                    emptyTitle: 'No Live Matches',
                    emptyMessage: 'Live ball-by-ball matches appear here.',
                  ),
                  _MatchList(
                    matches: completed,
                    emptyTitle: 'No Completed Matches',
                    emptyMessage:
                        'Completed match results and scorecards appear here.',
                  ),
                  _MatchList(
                    matches: cancelled,
                    emptyTitle: 'No Cancelled Matches',
                    emptyMessage:
                        'Cancelled or abandoned fixtures appear here.',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    if (embedded) return content;

    return Scaffold(
      appBar: AppBar(title: const Text('BEYOND 11 Matches')),
      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const CreateEditMatchScreen(),
                  ),
                );
              },
              icon: const Icon(Icons.add),
              label: const Text('Schedule Match'),
            )
          : null,
      body: content,
    );
  }
}

class _MatchList extends StatelessWidget {
  const _MatchList({
    required this.matches,
    required this.emptyTitle,
    required this.emptyMessage,
  });

  final List<CricketMatch> matches;
  final String emptyTitle;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    if (matches.isEmpty) {
      return EmptyStateView(
        icon: Icons.sports_cricket_outlined,
        illustration: BeyondIllustrationType.pitch,
        title: emptyTitle,
        message: emptyMessage,
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: matches.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
      itemBuilder: (context, index) {
        final match = matches[index];
        return MatchCard(
          match: match,
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => MatchDetailScreen(matchId: match.id),
              ),
            );
          },
        );
      },
    );
  }
}
