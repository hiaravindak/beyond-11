import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/mock/mock_repositories.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/match_repository.dart';
import '../../data/supabase_match_repository.dart';
import '../../domain/cricket_match.dart';

final matchRepositoryProvider = Provider<MatchRepository>((ref) {
  final isReady = ref.watch(supabaseReadyProvider);
  if (!isReady) return MockMatchRepository(ref.watch(mockClubStoreProvider));
  return SupabaseMatchRepository(client: ref.watch(supabaseClientProvider));
});

final matchesListProvider = StreamProvider<List<CricketMatch>>((ref) {
  return ref.watch(matchRepositoryProvider).watchMatches();
});

final matchDetailProvider =
    StreamProvider.family<CricketMatch?, String>((ref, matchId) {
  return ref.watch(matchRepositoryProvider).watchMatch(matchId);
});

final upcomingMatchesProvider = Provider<List<CricketMatch>>((ref) {
  final all = ref.watch(matchesListProvider).value ?? const [];
  return all.where((m) => m.status == MatchStatus.upcoming).toList();
});

final liveMatchesProvider = Provider<List<CricketMatch>>((ref) {
  final all = ref.watch(matchesListProvider).value ?? const [];
  return all.where((m) => m.status == MatchStatus.live).toList();
});

final completedMatchesProvider = Provider<List<CricketMatch>>((ref) {
  final all = ref.watch(matchesListProvider).value ?? const [];
  return all
      .where((m) => m.status == MatchStatus.completed)
      .toList()
      .reversed
      .toList();
});

final cancelledMatchesProvider = Provider<List<CricketMatch>>((ref) {
  final all = ref.watch(matchesListProvider).value ?? const [];
  return all
      .where(
        (m) =>
            m.status == MatchStatus.cancelled ||
            m.status == MatchStatus.abandoned,
      )
      .toList();
});

final nextUpcomingMatchProvider = Provider<CricketMatch?>((ref) {
  final upcoming = ref.watch(upcomingMatchesProvider);
  return upcoming.isEmpty ? null : upcoming.first;
});

final latestCompletedMatchProvider = Provider<CricketMatch?>((ref) {
  final completed = ref.watch(completedMatchesProvider);
  return completed.isEmpty ? null : completed.first;
});

class MatchController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<bool> createMatch({
    required String title,
    required String opponent,
    required String venue,
    required DateTime matchDate,
    required MatchFormat format,
    required int overs,
    required String createdBy,
    String? tossWinner,
    String? tossDecision,
    List<String> playingXiIds = const [],
    List<String> substituteIds = const [],
    String? captainId,
    String? wicketkeeperId,
    List<String> opponentPlayers = const [],
    String? opponentCaptain,
    String? opponentWicketkeeper,
    String? matchNotes,
    String? assignedScorerId,
    String? assignedScorerUserId,
    String? backupScorerId,
    String? backupScorerUserId,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(matchRepositoryProvider).createMatch(
            title: title,
            opponent: opponent,
            venue: venue,
            matchDate: matchDate,
            format: format,
            overs: overs,
            createdBy: createdBy,
            tossWinner: tossWinner,
            tossDecision: tossDecision,
            playingXiIds: playingXiIds,
            substituteIds: substituteIds,
            captainId: captainId,
            wicketkeeperId: wicketkeeperId,
            opponentPlayers: opponentPlayers,
            opponentCaptain: opponentCaptain,
            opponentWicketkeeper: opponentWicketkeeper,
            matchNotes: matchNotes,
            assignedScorerId: assignedScorerId,
            assignedScorerUserId: assignedScorerUserId,
            backupScorerId: backupScorerId,
            backupScorerUserId: backupScorerUserId,
          );
    });
    return !state.hasError;
  }

  Future<bool> updateMatch({
    required String matchId,
    required String title,
    required String opponent,
    required String venue,
    required DateTime matchDate,
    required MatchFormat format,
    required int overs,
    required MatchStatus status,
    String? tossWinner,
    String? tossDecision,
    List<String>? playingXiIds,
    List<String>? substituteIds,
    String? captainId,
    String? wicketkeeperId,
    List<String>? opponentPlayers,
    String? opponentCaptain,
    String? opponentWicketkeeper,
    String? matchNotes,
    String? assignedScorerId,
    String? assignedScorerUserId,
    String? backupScorerId,
    String? backupScorerUserId,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(matchRepositoryProvider).updateMatch(
            matchId: matchId,
            title: title,
            opponent: opponent,
            venue: venue,
            matchDate: matchDate,
            format: format,
            overs: overs,
            status: status,
            tossWinner: tossWinner,
            tossDecision: tossDecision,
            playingXiIds: playingXiIds,
            substituteIds: substituteIds,
            captainId: captainId,
            wicketkeeperId: wicketkeeperId,
            opponentPlayers: opponentPlayers,
            opponentCaptain: opponentCaptain,
            opponentWicketkeeper: opponentWicketkeeper,
            matchNotes: matchNotes,
            assignedScorerId: assignedScorerId,
            assignedScorerUserId: assignedScorerUserId,
            backupScorerId: backupScorerId,
            backupScorerUserId: backupScorerUserId,
          );
    });
    return !state.hasError;
  }

  Future<bool> assignScorer({
    required String matchId,
    String? assignedScorerId,
    String? assignedScorerUserId,
    String? backupScorerId,
    String? backupScorerUserId,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(matchRepositoryProvider).assignMatchScorer(
            matchId: matchId,
            assignedScorerId: assignedScorerId,
            assignedScorerUserId: assignedScorerUserId,
            backupScorerId: backupScorerId,
            backupScorerUserId: backupScorerUserId,
          );
    });
    return !state.hasError;
  }

  Future<bool> updatePlayingXi({
    required String matchId,
    required List<String> playingXiIds,
    required List<String> substituteIds,
    String? captainId,
    String? wicketkeeperId,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(matchRepositoryProvider).updatePlayingXi(
            matchId: matchId,
            playingXiIds: playingXiIds,
            substituteIds: substituteIds,
            captainId: captainId,
            wicketkeeperId: wicketkeeperId,
          );
    });
    return !state.hasError;
  }

  Future<bool> cancelMatch(String matchId) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(matchRepositoryProvider).cancelMatch(matchId);
    });
    return !state.hasError;
  }
}

final matchControllerProvider =
    AsyncNotifierProvider<MatchController, void>(MatchController.new);
