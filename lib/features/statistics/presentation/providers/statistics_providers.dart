import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/mock/mock_repositories.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../matches/domain/cricket_match.dart';
import '../../../matches/presentation/providers/match_providers.dart';
import '../../../players/presentation/providers/player_providers.dart';
import '../../../scoring/domain/delivery_event.dart';
import '../../data/statistics_repository.dart';
import '../../data/supabase_statistics_repository.dart';
import '../../domain/leaderboard_engine.dart';
import '../../domain/player_career_stats.dart';
import '../../domain/statistics_engine.dart';

final statisticsRepositoryProvider = Provider<StatisticsRepository>((ref) {
  final isReady = ref.watch(supabaseReadyProvider);
  if (!isReady) {
    return MockStatisticsRepository(ref.watch(mockClubStoreProvider));
  }
  return SupabaseStatisticsRepository(client: ref.watch(supabaseClientProvider));
});

final allDeliveriesByMatchProvider =
    StreamProvider<Map<String, List<DeliveryEvent>>>((ref) {
  return ref.watch(statisticsRepositoryProvider).watchAllDeliveriesByMatch();
});

class SeasonFilterNotifier extends Notifier<int?> {
  @override
  int? build() => null;

  void setSeason(int? year) => state = year;
}

final seasonFilterProvider =
    NotifierProvider<SeasonFilterNotifier, int?>(SeasonFilterNotifier.new);

class FormatFilterNotifier extends Notifier<MatchFormat?> {
  @override
  MatchFormat? build() => null;

  void setFormat(MatchFormat? format) => state = format;
}

final formatFilterProvider =
    NotifierProvider<FormatFilterNotifier, MatchFormat?>(
  FormatFilterNotifier.new,
);

final availableSeasonsProvider = Provider<List<int>>((ref) {
  final matches = ref.watch(matchesListProvider).value ?? const [];
  final years = matches
      .where((m) => m.status == MatchStatus.completed)
      .map((m) => m.matchDate.year)
      .toSet()
      .toList()
    ..sort((a, b) => b.compareTo(a));
  return years;
});

final squadCareerStatsProvider = Provider<List<PlayerCareerStats>>((ref) {
  final squad = ref.watch(playersListProvider).value ?? const [];
  final matches = ref.watch(matchesListProvider).value ?? const [];
  final deliveries = ref.watch(allDeliveriesByMatchProvider).value ?? const {};
  final seasonYear = ref.watch(seasonFilterProvider);
  final formatFilter = ref.watch(formatFilterProvider);

  return StatisticsEngine.computeCareerStatsForSquad(
    squad: squad,
    matches: matches,
    deliveriesByMatch: deliveries,
    seasonYear: seasonYear,
    formatFilter: formatFilter,
  );
});

/// Unfiltered all-time career stats for a specific player profile.
final playerCareerStatsProvider =
    Provider.family<PlayerCareerStats?, String>((ref, playerId) {
  final squad = ref.watch(playersListProvider).value ?? const [];
  final matches = ref.watch(matchesListProvider).value ?? const [];
  final deliveries = ref.watch(allDeliveriesByMatchProvider).value ?? const {};

  final all = StatisticsEngine.computeCareerStatsForSquad(
    squad: squad,
    matches: matches,
    deliveriesByMatch: deliveries,
  );
  return all.where((s) => s.player.id == playerId).firstOrNull;
});

final leaderboardEntriesProvider =
    Provider.family<List<LeaderboardEntry>, LeaderboardCategory>(
  (ref, category) {
    final allStats = ref.watch(squadCareerStatsProvider);
    return LeaderboardEngine.rank(allStats, category);
  },
);
