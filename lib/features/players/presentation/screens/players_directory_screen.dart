import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/beyond_illustrations.dart';
import '../../../../core/widgets/editorial_components.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../providers/player_providers.dart';
import '../widgets/player_card.dart';
import 'player_detail_screen.dart';

class PlayersDirectoryScreen extends ConsumerWidget {
  const PlayersDirectoryScreen({super.key});

  static const _roles = [
    'All',
    'Batter',
    'Bowler',
    'All-Rounder',
    'Wicketkeeper-Batter',
    'Wicketkeeper',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playersAsync = ref.watch(filteredPlayersProvider);
    final selectedRole = ref.watch(playerRoleFilterProvider);

    return ResponsiveContent(
      maxWidth: 960,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.xs,
            ),
            child: TextField(
              onChanged: (val) =>
                  ref.read(playerSearchQueryProvider.notifier).setQuery(val),
              decoration: const InputDecoration(
                hintText: 'Search by name, jersey name, or #number...',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              itemCount: _roles.length,
              separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.xs),
              itemBuilder: (context, index) {
                final role = _roles[index];
                final isSelected = role == selectedRole;
                return FilterChip(
                  label: Text(role),
                  selected: isSelected,
                  onSelected: (_) =>
                      ref.read(playerRoleFilterProvider.notifier).setRole(role),
                );
              },
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Expanded(
            child: playersAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => ErrorStateView(
                message: 'Unable to load squad: $err',
              ),
              data: (players) {
                if (players.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.groups_outlined,
                    illustration: BeyondIllustrationType.squad,
                    title: 'No Squad Players Found',
                    message: 'Try clearing your search or role filter.',
                  );
                }

                return LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth >= 600) {
                      return GridView.builder(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: AppSpacing.sm,
                          crossAxisSpacing: AppSpacing.sm,
                          mainAxisExtent: 112,
                        ),
                        itemCount: players.length,
                        itemBuilder: (context, index) {
                          final player = players[index];
                          return PlayerCard(
                            player: player,
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      PlayerDetailScreen(playerId: player.id),
                                ),
                              );
                            },
                          );
                        },
                      );
                    }

                    return ListView.separated(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      itemCount: players.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSpacing.sm),
                      itemBuilder: (context, index) {
                        final player = players[index];
                        return PlayerCard(
                          player: player,
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    PlayerDetailScreen(playerId: player.id),
                              ),
                            );
                          },
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
