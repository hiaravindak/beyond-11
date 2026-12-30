import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/editorial_components.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../players/presentation/providers/player_providers.dart';
import '../../../scoring/presentation/screens/live_scoring_screen.dart';
import '../../domain/cricket_match.dart';
import '../providers/match_providers.dart';
import '../widgets/playing_xi_editor.dart';

/// Dedicated Playing XI, batting order, captain, wicketkeeper, and substitutes
/// management screen — also used as the pre-match-start review gate.
class ManagePlayingXiScreen extends ConsumerStatefulWidget {
  const ManagePlayingXiScreen({
    super.key,
    required this.match,
    this.isMatchStartFlow = false,
  });

  final CricketMatch match;
  final bool isMatchStartFlow;

  @override
  ConsumerState<ManagePlayingXiScreen> createState() =>
      _ManagePlayingXiScreenState();
}

class _ManagePlayingXiScreenState extends ConsumerState<ManagePlayingXiScreen> {
  late PlayingXiDraft _draft;
  bool _initializedFromSuggested = false;

  @override
  void initState() {
    super.initState();
    _draft = PlayingXiDraft(
      playingXiIds: widget.match.playingXiIds,
      substituteIds: widget.match.substituteIds,
      captainId: widget.match.captainId,
      wicketkeeperId: widget.match.wicketkeeperId,
    );
  }

  Future<void> _save({required bool proceedToStart}) async {
    if (proceedToStart && !_draft.isValidXi) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _draft.validationMessage ??
                'Select 11 players before starting the match.',
          ),
        ),
      );
      return;
    }

    final ok =
        await ref.read(matchControllerProvider.notifier).updatePlayingXi(
              matchId: widget.match.id,
              playingXiIds: _draft.playingXiIds,
              substituteIds: _draft.substituteIds,
              captainId: _draft.captainId,
              wicketkeeperId: _draft.wicketkeeperId,
            );

    if (!ok || !mounted) return;

    if (proceedToStart) {
      final updatedMatch = CricketMatch(
        id: widget.match.id,
        title: widget.match.title,
        opponent: widget.match.opponent,
        venue: widget.match.venue,
        matchDate: widget.match.matchDate,
        format: widget.match.format,
        overs: widget.match.overs,
        status: widget.match.status,
        tossWinner: widget.match.tossWinner,
        tossDecision: widget.match.tossDecision,
        resultSummary: widget.match.resultSummary,
        winnerTeam: widget.match.winnerTeam,
        margin: widget.match.margin,
        playerOfTheMatchId: widget.match.playerOfTheMatchId,
        playerOfTheMatchName: widget.match.playerOfTheMatchName,
        playingXiIds: _draft.playingXiIds,
        substituteIds: _draft.substituteIds,
        captainId: _draft.captainId,
        wicketkeeperId: _draft.wicketkeeperId,
        isSampleData: widget.match.isSampleData,
        createdBy: widget.match.createdBy,
      );
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => LiveScoringScreen(match: updatedMatch),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Playing XI saved.')),
      );
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rosterAsync = ref.watch(playersListProvider);
    final matchState = ref.watch(matchControllerProvider);
    final isLocked = widget.match.status == MatchStatus.live ||
        widget.match.status == MatchStatus.completed;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.isMatchStartFlow
              ? 'Review XI & Start Match'
              : 'Manage Playing XI',
        ),
      ),
      body: ResponsiveContent(
        maxWidth: 820,
        child: rosterAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => ErrorStateView(message: 'Unable to load roster: $err'),
          data: (roster) {
            if (!_initializedFromSuggested &&
                _draft.playingXiIds.isEmpty &&
                !isLocked) {
              _initializedFromSuggested = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && _draft.playingXiIds.isEmpty) {
                  setState(() {
                    _draft = PlayingXiDraft.suggestedFromRoster(roster);
                  });
                }
              });
            }

            return Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    children: [
                      if (isLocked) ...[
                        const EditorialNoticeBanner(
                          message:
                              'Match has started or completed. Official Playing XI is locked to preserve scorecard consistency.',
                          icon: Icons.lock_outline_rounded,
                          color: AppColors.info,
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ],
                      if (matchState.hasError) ...[
                        EditorialNoticeBanner(
                          message: matchState.error.toString(),
                          icon: Icons.error_outline_rounded,
                          color: AppColors.error,
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ],
                      PlayingXiEditor(
                        roster: roster,
                        draft: _draft,
                        readOnly: isLocked,
                        onChanged: (next) => setState(() => _draft = next),
                      ),
                    ],
                  ),
                ),
                if (!isLocked)
                  SafeArea(
                    top: false,
                    child: Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(
                            color: Theme.of(context).dividerColor,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: matchState.isLoading
                                  ? null
                                  : () => _save(proceedToStart: false),
                              child: const Text('Save XI'),
                            ),
                          ),
                          if (widget.isMatchStartFlow) ...[
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: FilledButton(
                                onPressed: matchState.isLoading ||
                                        !_draft.isValidXi
                                    ? null
                                    : () => _save(proceedToStart: true),
                                child: const Text('Confirm & Start'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
