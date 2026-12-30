import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/updates/app_update_service.dart';
import '../../../../core/widgets/editorial_components.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../auth/domain/app_user.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../matches/data/match_repository.dart';
import '../../../matches/domain/cricket_match.dart';
import '../../../matches/presentation/providers/match_providers.dart';
import '../../../matches/presentation/screens/manage_playing_xi_screen.dart';
import '../../../players/domain/player_profile.dart';
import '../../../players/presentation/providers/player_providers.dart';
import '../../data/scoring_repository.dart';
import '../../domain/delivery_event.dart';
import '../../domain/innings_state.dart';
import '../../domain/scoring_engine.dart';
import '../providers/scoring_providers.dart';
import 'match_scorecard_screen.dart';

class LiveScoringScreen extends ConsumerStatefulWidget {
  const LiveScoringScreen({super.key, required this.match});

  final CricketMatch match;

  @override
  ConsumerState<LiveScoringScreen> createState() => _LiveScoringScreenState();
}

class _LiveScoringScreenState extends ConsumerState<LiveScoringScreen>
    with WidgetsBindingObserver {
  int _activeInnings = 1;
  bool _isRecording = false;

  String? _strikerId;
  String? _strikerName;
  String? _nonStrikerId;
  String? _nonStrikerName;
  String? _bowlerId;
  String? _bowlerName;

  ExtraType _selectedExtra = ExtraType.none;
  late final AppUpdateService _updateService;

  bool _isClaimingScorer = false;
  bool _claimGranted = false;
  bool _claimLockedByOther = false;
  String? _claimError;
  String? _claimedForUserId;
  Timer? _claimRenewTimer;
  bool _isRenewingClaim = false;
  bool _releaseDispatched = false;
  late final MatchRepository _matchRepository;

  static const Duration _claimRenewInterval = Duration(minutes: 10);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _updateService = ref.read(appUpdateServiceProvider);
    _matchRepository = ref.read(matchRepositoryProvider);
    _updateService.isLiveScoringActive = true;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _claimGranted) {
      _renewClaimSafely();
      _startClaimRenewTimer();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _claimRenewTimer?.cancel();
      _claimRenewTimer = null;
    }
  }

  void _startClaimRenewTimer() {
    _claimRenewTimer?.cancel();
    _claimRenewTimer = Timer.periodic(_claimRenewInterval, (_) {
      if (mounted && _claimGranted) {
        _renewClaimSafely();
      }
    });
  }

  Future<void> _renewClaimSafely() async {
    final uid = _claimedForUserId;
    if (!_claimGranted || _isRenewingClaim || uid == null) return;
    _isRenewingClaim = true;
    try {
      final renewed = await _matchRepository.renewMatchScorerClaim(
        matchId: widget.match.id,
        userId: uid,
      );
      if (!mounted) return;
      if (!renewed) {
        _claimRenewTimer?.cancel();
        _claimRenewTimer = null;
        setState(() {
          _claimGranted = false;
          _claimLockedByOther = true;
          _claimError =
              'Your scoring claim expired or was handed over. Tap Retry to re-claim.';
        });
      }
    } catch (_) {
      // Transient network errors should not interrupt active offline scoring.
    } finally {
      _isRenewingClaim = false;
    }
  }

  Future<void> _ensureScorerClaim(
    CricketMatch match,
    AppUser user, {
    bool force = false,
  }) async {
    if (_isClaimingScorer) return;
    setState(() {
      _isClaimingScorer = true;
      _claimError = null;
      _claimLockedByOther = false;
      _claimedForUserId = user.uid;
    });

    try {
      final result = await _matchRepository.claimMatchScorer(
        matchId: match.id,
        userId: user.uid,
        force: force,
      );
      if (!mounted) return;
      setState(() {
        _isClaimingScorer = false;
        _claimGranted = result.claimed;
        _claimLockedByOther = !result.claimed;
        _releaseDispatched = false;
        _claimError = result.claimed
            ? null
            : (result.message ??
                'Another authorised scorer is currently active on this match.');
      });
      if (result.claimed) {
        _startClaimRenewTimer();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isClaimingScorer = false;
        _claimGranted = false;
        _claimLockedByOther = false;
        _claimError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _claimRenewTimer?.cancel();
    _claimRenewTimer = null;
    final uid = _claimedForUserId;
    if (_claimGranted && !_releaseDispatched && uid != null) {
      _releaseDispatched = true;
      unawaited(
        _matchRepository
            .releaseMatchScorer(matchId: widget.match.id, userId: uid)
            .catchError((_) => false),
      );
    }
    _updateService.isLiveScoringActive = false;
    super.dispose();
  }

  void _syncActivePlayersFromState(InningsComputedState computed) {
    if (computed.nextStrikerId != null && _strikerId == null) {
      _strikerId = computed.nextStrikerId;
      _strikerName = computed.batters
          .where((b) => b.playerId == _strikerId)
          .firstOrNull
          ?.playerName;
    }
    if (computed.nextNonStrikerId != null && _nonStrikerId == null) {
      _nonStrikerId = computed.nextNonStrikerId;
      _nonStrikerName = computed.batters
          .where((b) => b.playerId == _nonStrikerId)
          .firstOrNull
          ?.playerName;
    }
    if (computed.lastBowlerId != null && _bowlerId == null) {
      _bowlerId = computed.lastBowlerId;
      _bowlerName = computed.bowlers
          .where((b) => b.playerId == _bowlerId)
          .firstOrNull
          ?.playerName;
    }
  }

  void _applyNextBatters(InningsComputedState nextState) {
    if (nextState.nextStrikerId != null) {
      _strikerId = nextState.nextStrikerId;
      _strikerName = nextState.batters
          .where((b) => b.playerId == _strikerId)
          .firstOrNull
          ?.playerName;
    } else {
      _strikerId = null;
      _strikerName = null;
    }
    if (nextState.nextNonStrikerId != null) {
      _nonStrikerId = nextState.nextNonStrikerId;
      _nonStrikerName = nextState.batters
          .where((b) => b.playerId == _nonStrikerId)
          .firstOrNull
          ?.playerName;
    } else {
      _nonStrikerId = null;
      _nonStrikerName = null;
    }
    if (nextState.lastBowlerId != null) {
      _bowlerId = nextState.lastBowlerId;
      _bowlerName = nextState.bowlers
          .where((b) => b.playerId == _bowlerId)
          .firstOrNull
          ?.playerName;
    }
  }

  Future<void> _startInningsDialog(
    BuildContext context, {
    required int inningsNumber,
    int? target,
  }) async {
    var beyond11Batting = inningsNumber == 1;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Start Innings $inningsNumber'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Select which team is batting in this innings:'),
                  const SizedBox(height: AppSpacing.sm),
                  RadioGroup<bool>(
                    groupValue: beyond11Batting,
                    onChanged: (v) =>
                        setDialogState(() => beyond11Batting = v ?? true),
                    child: Column(
                      children: [
                        const RadioListTile<bool>(
                          value: true,
                          title: Text(AppConstants.appName),
                        ),
                        RadioListTile<bool>(
                          value: false,
                          title: Text(widget.match.opponent),
                        ),
                      ],
                    ),
                  ),
                  if (target != null)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.xs),
                      child: Text(
                        'Target: $target runs',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Start'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;

    final config = InningsConfig(
      matchId: widget.match.id,
      inningsNumber: inningsNumber,
      battingTeamName:
          beyond11Batting ? AppConstants.appName : widget.match.opponent,
      bowlingTeamName:
          beyond11Batting ? widget.match.opponent : AppConstants.appName,
      maxOvers: widget.match.overs,
      target: target,
    );

    await ref
        .read(matchScoringProvider(widget.match.id).notifier)
        .startInnings(config);

    if (!mounted) return;
    setState(() {
      _activeInnings = inningsNumber;
      _strikerId = null;
      _strikerName = null;
      _nonStrikerId = null;
      _nonStrikerName = null;
      _bowlerId = null;
      _bowlerName = null;
      _selectedExtra = ExtraType.none;
    });
  }

  Future<void> _selectPlayer({
    required String roleLabel,
    required List<PlayerProfile> squad,
    required void Function(String id, String name) onSelected,
  }) async {
    var customName = '';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        final maxHeight = MediaQuery.sizeOf(ctx).height * 0.72;
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              left: AppSpacing.md,
              right: AppSpacing.md,
              top: AppSpacing.md,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + AppSpacing.md,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Select $roleLabel',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          onChanged: (v) => customName = v,
                          decoration: const InputDecoration(
                            labelText: 'Or enter opponent / player name',
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      FilledButton(
                        onPressed: () {
                          final name = customName.trim();
                          if (name.isEmpty) return;
                          onSelected(
                            'ext_${name.toLowerCase().replaceAll(' ', '_')}',
                            name,
                          );
                          Navigator.of(ctx).pop();
                        },
                        child: const Text('Use'),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Flexible(
                    child: ListView.separated(
                      itemCount: squad.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (ctx, i) {
                        final p = squad[i];
                        return ListTile(
                          leading: JerseyBadge(
                            jerseyNumber: p.jerseyNumber,
                            compact: true,
                          ),
                          title: Text(p.displayName),
                          subtitle: Text(
                            '${p.jerseyName} • ${p.primaryRole}',
                          ),
                          onTap: () {
                            onSelected(p.id, p.displayName);
                            Navigator.of(ctx).pop();
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _recordBall({
    required int runs,
    required InningsComputedState computed,
    required List<DeliveryEvent> inningsEvents,
  }) async {
    if (_isRecording) return;
    if (_strikerId == null || _nonStrikerId == null || _bowlerId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select Striker, Non-Striker, and Bowler first.'),
        ),
      );
      return;
    }

    setState(() => _isRecording = true);
    try {
      final nextSeq = inningsEvents.isEmpty
          ? 1
          : inningsEvents
                  .map((e) => e.sequenceNumber)
                  .reduce((a, b) => a > b ? a : b) +
              1;

      int runsOffBat = 0;
      int extraRuns = 0;
      switch (_selectedExtra) {
        case ExtraType.none:
          runsOffBat = runs;
        case ExtraType.wide:
          extraRuns = 1 + runs;
        case ExtraType.noBall:
          extraRuns = 1;
          runsOffBat = runs;
        case ExtraType.bye:
        case ExtraType.legBye:
          extraRuns = runs;
      }

      final event = DeliveryEvent(
        id: DeliveryEvent.buildId(widget.match.id, _activeInnings, nextSeq),
        matchId: widget.match.id,
        inningsNumber: _activeInnings,
        sequenceNumber: nextSeq,
        strikerId: _strikerId!,
        strikerName: _strikerName!,
        nonStrikerId: _nonStrikerId!,
        nonStrikerName: _nonStrikerName!,
        bowlerId: _bowlerId!,
        bowlerName: _bowlerName!,
        runsOffBat: runsOffBat,
        extraType: _selectedExtra,
        extraRuns: extraRuns,
        createdAt: DateTime.now(),
      );

      await ref
          .read(matchScoringProvider(widget.match.id).notifier)
          .recordDelivery(event);

      final updatedEvents = [...inningsEvents, event];
      final nextState = ScoringEngine.computeInnings(
        inningsNumber: _activeInnings,
        battingTeamName: computed.battingTeamName,
        bowlingTeamName: computed.bowlingTeamName,
        maxOvers: computed.maxOvers,
        events: updatedEvents,
        target: computed.target,
      );

      if (!mounted) return;
      setState(() {
        _selectedExtra = ExtraType.none;
        _applyNextBatters(nextState);
      });
    } finally {
      if (mounted) {
        setState(() => _isRecording = false);
      }
    }
  }

  Future<void> _recordWicket({
    required InningsComputedState computed,
    required List<DeliveryEvent> inningsEvents,
    required List<PlayerProfile> squad,
  }) async {
    if (_isRecording) return;
    if (_strikerId == null || _nonStrikerId == null || _bowlerId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select Striker, Non-Striker, and Bowler first.'),
        ),
      );
      return;
    }

    DismissalType dismissalType = DismissalType.caught;
    bool strikerDismissed = true;
    int completedRuns = 0;
    PlayerProfile? selectedFielder;
    var customFielder = '';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Record Wicket'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 380,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<DismissalType>(
                    initialValue: dismissalType,
                    decoration:
                        const InputDecoration(labelText: 'Dismissal Type'),
                    items: DismissalType.values
                        .map(
                          (d) => DropdownMenuItem(
                            value: d,
                            child: Text(d.label),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setDialogState(
                      () => dismissalType = v ?? DismissalType.caught,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  RadioGroup<bool>(
                    groupValue: strikerDismissed,
                    onChanged: (v) =>
                        setDialogState(() => strikerDismissed = v ?? true),
                    child: Column(
                      children: [
                        RadioListTile<bool>(
                          value: true,
                          title: Text('Striker: $_strikerName'),
                        ),
                        RadioListTile<bool>(
                          value: false,
                          title: Text('Non-Striker: $_nonStrikerName'),
                        ),
                      ],
                    ),
                  ),
                  if (dismissalType == DismissalType.runOut) ...[
                    DropdownButtonFormField<int>(
                      initialValue: completedRuns,
                      decoration: const InputDecoration(
                        labelText: 'Runs Completed Before Run Out',
                      ),
                      items: [0, 1, 2, 3]
                          .map(
                            (r) => DropdownMenuItem(
                              value: r,
                              child: Text('$r run(s)'),
                            ),
                          )
                          .toList(),
                      onChanged: (v) =>
                          setDialogState(() => completedRuns = v ?? 0),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  DropdownButtonFormField<PlayerProfile?>(
                    initialValue: selectedFielder,
                    decoration: const InputDecoration(
                      labelText: 'Squad Fielder (optional)',
                    ),
                    items: [
                      const DropdownMenuItem<PlayerProfile?>(
                        value: null,
                        child: Text('None / Opposition / Custom'),
                      ),
                      ...squad.map(
                        (p) => DropdownMenuItem<PlayerProfile?>(
                          value: p,
                          child: Text(
                            '#${p.formattedJerseyNumber} ${p.displayName}',
                          ),
                        ),
                      ),
                    ],
                    onChanged: (v) =>
                        setDialogState(() => selectedFielder = v),
                  ),
                  if (selectedFielder == null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    TextField(
                      onChanged: (v) => customFielder = v,
                      decoration: const InputDecoration(
                        labelText: 'Custom / Opposition Fielder Name',
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Confirm Wicket'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isRecording = true);
    try {
      final nextSeq = inningsEvents.isEmpty
          ? 1
          : inningsEvents
                  .map((e) => e.sequenceNumber)
                  .reduce((a, b) => a > b ? a : b) +
              1;

      final trimmedFielder = customFielder.trim();
      final event = DeliveryEvent(
        id: DeliveryEvent.buildId(widget.match.id, _activeInnings, nextSeq),
        matchId: widget.match.id,
        inningsNumber: _activeInnings,
        sequenceNumber: nextSeq,
        strikerId: _strikerId!,
        strikerName: _strikerName!,
        nonStrikerId: _nonStrikerId!,
        nonStrikerName: _nonStrikerName!,
        bowlerId: _bowlerId!,
        bowlerName: _bowlerName!,
        runsOffBat: completedRuns,
        extraType: _selectedExtra,
        extraRuns: _selectedExtra == ExtraType.wide ||
                _selectedExtra == ExtraType.noBall
            ? 1
            : 0,
        isWicket: true,
        dismissalType: dismissalType,
        dismissedBatterId: strikerDismissed ? _strikerId : _nonStrikerId,
        dismissedBatterName:
            strikerDismissed ? _strikerName : _nonStrikerName,
        fielderId: selectedFielder?.id,
        fielderName: selectedFielder?.displayName ??
            (trimmedFielder.isEmpty ? null : trimmedFielder),
        createdAt: DateTime.now(),
      );

      await ref
          .read(matchScoringProvider(widget.match.id).notifier)
          .recordDelivery(event);

      final nextState = ScoringEngine.computeInnings(
        inningsNumber: _activeInnings,
        battingTeamName: computed.battingTeamName,
        bowlingTeamName: computed.bowlingTeamName,
        maxOvers: computed.maxOvers,
        events: [...inningsEvents, event],
        target: computed.target,
      );

      if (!mounted) return;
      setState(() {
        _selectedExtra = ExtraType.none;
        _applyNextBatters(nextState);
      });
    } finally {
      if (mounted) {
        setState(() => _isRecording = false);
      }
    }
  }

  Future<void> _undoLastBall({
    required InningsComputedState computed,
    required List<DeliveryEvent> inningsEvents,
  }) async {
    if (_isRecording || inningsEvents.isEmpty) return;
    setState(() => _isRecording = true);
    try {
      await ref
          .read(matchScoringProvider(widget.match.id).notifier)
          .undoLastDelivery(_activeInnings);

      final sorted = [...inningsEvents]
        ..sort((a, b) => a.sequenceNumber.compareTo(b.sequenceNumber));
      sorted.removeLast();

      final reverted = ScoringEngine.computeInnings(
        inningsNumber: _activeInnings,
        battingTeamName: computed.battingTeamName,
        bowlingTeamName: computed.bowlingTeamName,
        maxOvers: computed.maxOvers,
        events: sorted,
        target: computed.target,
      );

      if (!mounted) return;
      setState(() => _applyNextBatters(reverted));
    } finally {
      if (mounted) {
        setState(() => _isRecording = false);
      }
    }
  }

  Future<void> _publishMatchDialog({
    required InningsComputedState inn1,
    required InningsComputedState inn2,
    required List<PlayerProfile> squad,
  }) async {
    final result = ScoringEngine.computeMatchResult(
      firstInnings: inn1,
      secondInnings: inn2,
    );
    PlayerProfile? potm = squad.isNotEmpty ? squad.first : null;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Publish Match Result'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 380,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    result.summary,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (squad.isNotEmpty)
                    DropdownButtonFormField<PlayerProfile>(
                      initialValue: potm,
                      decoration: const InputDecoration(
                        labelText: 'Player of the Match',
                      ),
                      items: squad
                          .map(
                            (p) => DropdownMenuItem(
                              value: p,
                              child: Text(
                                '${p.displayName} (#${p.formattedJerseyNumber})',
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setDialogState(() => potm = v),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Publish Result'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;
    await ref.read(matchScoringProvider(widget.match.id).notifier).publishResult(
          resultSummary: result.summary,
          winnerTeam: result.winner,
          margin: result.margin,
          playerOfTheMatchId: potm?.id ?? '',
          playerOfTheMatchName:
              potm?.displayName ?? AppConstants.superAdminName,
        );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Published: ${result.summary}')),
      );
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => MatchScorecardScreen(match: widget.match),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authStateProvider).value;
    final currentMatch =
        ref.watch(matchDetailProvider(widget.match.id)).value ?? widget.match;

    if (!currentMatch.canScore(user)) {
      return Scaffold(
        appBar: AppBar(title: Text('Live Scoring • ${currentMatch.opponent}')),
        body: const SafeArea(
          top: false,
          child: ErrorStateView(
            message:
                'You are not authorised to score this match. Contact Super Admin AK (#33) to be assigned as scorer.',
          ),
        ),
      );
    }

    if (user != null && _claimedForUserId != user.uid && !_isClaimingScorer) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _claimedForUserId != user.uid && !_isClaimingScorer) {
          _ensureScorerClaim(currentMatch, user);
        }
      });
    }

    if (!_claimGranted) {
      return Scaffold(
        appBar: AppBar(title: Text('Live Scoring • ${currentMatch.opponent}')),
        body: SafeArea(
          top: false,
          child: _isClaimingScorer || _claimedForUserId == null
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ErrorStateView(
                      message: _claimError ??
                          'Another authorised scorer is currently active on this match.',
                      onRetry: user == null
                          ? null
                          : () => _ensureScorerClaim(currentMatch, user),
                    ),
                    if (user != null &&
                        user.role.isSuperAdmin &&
                        _claimLockedByOther) ...[
                      const SizedBox(height: AppSpacing.sm),
                      FilledButton.icon(
                        onPressed: () => _ensureScorerClaim(
                          currentMatch,
                          user,
                          force: true,
                        ),
                        icon: const Icon(Icons.admin_panel_settings_outlined),
                        label: const Text('Force Handover (Admin)'),
                      ),
                    ],
                  ],
                ),
        ),
      );
    }

    final scoringState = ref.watch(matchScoringProvider(widget.match.id));
    final configs =
        ref.watch(inningsConfigsProvider(widget.match.id)).value ?? const [];
    final squad = ref.watch(playersListProvider).value ?? const [];

    final inn1Config =
        configs.where((c) => c.inningsNumber == 1).firstOrNull ??
            InningsConfig(
              matchId: widget.match.id,
              inningsNumber: 1,
              battingTeamName: AppConstants.appName,
              bowlingTeamName: widget.match.opponent,
              maxOvers: widget.match.overs,
            );

    final inn1Events =
        scoringState.events.where((e) => e.inningsNumber == 1).toList();
    final inn1State = ScoringEngine.computeInnings(
      inningsNumber: 1,
      battingTeamName: inn1Config.battingTeamName,
      bowlingTeamName: inn1Config.bowlingTeamName,
      maxOvers: inn1Config.maxOvers,
      events: inn1Events,
      isDeclared: inn1Config.isDeclared,
    );

    final inn2Config = configs.where((c) => c.inningsNumber == 2).firstOrNull;
    final inn2Events =
        scoringState.events.where((e) => e.inningsNumber == 2).toList();
    final inn2State = inn2Config != null
        ? ScoringEngine.computeInnings(
            inningsNumber: 2,
            battingTeamName: inn2Config.battingTeamName,
            bowlingTeamName: inn2Config.bowlingTeamName,
            maxOvers: inn2Config.maxOvers,
            events: inn2Events,
            target: inn2Config.target ?? (inn1State.totalRuns + 1),
            isDeclared: inn2Config.isDeclared,
          )
        : null;

    final activeState =
        (_activeInnings == 2 && inn2State != null) ? inn2State : inn1State;
    final activeEvents = _activeInnings == 2 ? inn2Events : inn1Events;
    final sortedEvents = [...activeEvents]
      ..sort((a, b) => a.sequenceNumber.compareTo(b.sequenceNumber));
    final lastEvent = sortedEvents.lastOrNull;

    _syncActivePlayersFromState(activeState);

    final strikerStats = activeState.batters
        .where((b) => b.playerId == _strikerId)
        .firstOrNull;
    final nonStrikerStats = activeState.batters
        .where((b) => b.playerId == _nonStrikerId)
        .firstOrNull;
    final bowlerStats = activeState.bowlers
        .where((b) => b.playerId == _bowlerId)
        .firstOrNull;

    final isOverComplete = activeState.legalBalls > 0 &&
        activeState.legalBalls % 6 == 0 &&
        !activeState.isCompleted;

    return Scaffold(
      appBar: AppBar(
        title: Text('Live Scoring • ${widget.match.opponent}'),
        actions: [
          IconButton(
            tooltip: 'Delivery History & Corrections',
            onPressed: activeEvents.isEmpty
                ? null
                : () => _showDeliveryHistorySheet(
                      events: activeEvents,
                      squad: squad,
                    ),
            icon: const Icon(Icons.history_rounded),
          ),
          IconButton(
            tooltip: 'View Scorecard',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => MatchScorecardScreen(match: widget.match),
                ),
              );
            },
            icon: const Icon(Icons.scoreboard_outlined),
          ),
        ],
      ),
      body: ResponsiveContent(
        maxWidth: 720,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            if (scoringState.pendingSyncCount > 0 ||
                scoringState.syncError != null) ...[
              EditorialNoticeBanner(
                message:
                    'Offline Queue: ${scoringState.pendingSyncCount} event(s) saved locally',
                icon: Icons.cloud_off_rounded,
                color: AppColors.warning,
                actionLabel: scoringState.isSyncing ? 'Syncing' : 'Sync',
                onAction: scoringState.isSyncing
                    ? null
                    : () => ref
                        .read(matchScoringProvider(widget.match.id).notifier)
                        .syncNow(),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],

            if (widget.match.status == MatchStatus.upcoming &&
                !widget.match.hasValidPlayingXi) ...[
              EditorialNoticeBanner(
                message:
                    'Playing XI incomplete (${widget.match.playingXiIds.length}/11). Complete the official 11-player XI before starting the match.',
                icon: Icons.warning_amber_rounded,
                color: AppColors.warning,
                actionLabel: 'Manage XI',
                onAction: () {
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute<void>(
                      builder: (_) => ManagePlayingXiScreen(
                        match: widget.match,
                        isMatchStartFlow: true,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: AppSpacing.sm),
            ],

            if (configs.isEmpty) ...[
              FilledButton.icon(
                onPressed: widget.match.status == MatchStatus.upcoming &&
                        !widget.match.hasValidPlayingXi
                    ? null
                    : () => _startInningsDialog(context, inningsNumber: 1),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Initialize 1st Innings & Go Live'),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],

            // Innings Switcher (when 2nd innings exists)
            if (inn2State != null) ...[
              SegmentedButton<int>(
                segments: [
                  ButtonSegment(
                    value: 1,
                    label: Text(
                      '1st Inn (${inn1State.totalRuns}/${inn1State.wickets})',
                    ),
                  ),
                  ButtonSegment(
                    value: 2,
                    label: Text(
                      '2nd Inn (${inn2State.totalRuns}/${inn2State.wickets})',
                    ),
                  ),
                ],
                selected: {_activeInnings},
                onSelectionChanged: (sel) {
                  setState(() {
                    _activeInnings = sel.first;
                    _strikerId = null;
                    _strikerName = null;
                    _nonStrikerId = null;
                    _nonStrikerName = null;
                    _bowlerId = null;
                    _bowlerName = null;
                  });
                },
              ),
              const SizedBox(height: AppSpacing.sm),
            ],

            // Live Score Banner
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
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
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '${activeState.battingTeamName} • Innings ${activeState.inningsNumber}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.goldBright,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        'CRR ${activeState.currentRunRate.toStringAsFixed(2)}',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpacing.sm,
                    runSpacing: 2,
                    children: [
                      Text(
                        '${activeState.totalRuns}/${activeState.wickets}',
                        style:
                            Theme.of(context).textTheme.displayMedium?.copyWith(
                          color: Colors.white,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      Text(
                        '(${activeState.oversString} / ${activeState.maxOvers} Ov)',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 16,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  if (activeState.target != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Target ${activeState.target} • Need ${activeState.runsRequired} off ${activeState.ballsRemaining} balls • RRR ${activeState.requiredRunRate!.toStringAsFixed(2)}',
                      style: const TextStyle(
                        color: AppColors.goldBright,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ],
                  if (activeState.currentOverBadges.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: activeState.currentOverBadges
                          .map(
                            (b) => Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: b == 'W'
                                    ? AppColors.error
                                    : Colors.white.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                b,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                  if (lastEvent != null) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Last ball: #${lastEvent.sequenceNumber} • ${lastEvent.shortBadge} (${lastEvent.strikerName})',
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),

            if (isOverComplete) ...[
              const EditorialNoticeBanner(
                message:
                    'Over complete — tap Bowler below to confirm or select next bowler.',
                icon: Icons.sports_cricket_rounded,
              ),
              const SizedBox(height: AppSpacing.sm),
            ],

            if (activeState.isCompleted) ...[
              EditorialNoticeBanner(
                message: 'Innings ${activeState.inningsNumber} is complete.',
                icon: Icons.flag_rounded,
                color: AppColors.success,
              ),
              const SizedBox(height: AppSpacing.sm),
            ],

            // Active Batters & Bowler
            EditorialSurfaceGroup(
              children: [
                _ActivePlayerRow(
                  label: 'Striker *',
                  name: _strikerName ?? 'Select Striker',
                  statsText: strikerStats != null
                      ? '${strikerStats.runs} (${strikerStats.balls})'
                      : null,
                  onTap: () => _selectPlayer(
                    roleLabel: 'Striker',
                    squad: squad,
                    onSelected: (id, name) => setState(() {
                      _strikerId = id;
                      _strikerName = name;
                    }),
                  ),
                ),
                _ActivePlayerRow(
                  label: 'Non-Striker',
                  name: _nonStrikerName ?? 'Select Non-Striker',
                  statsText: nonStrikerStats != null
                      ? '${nonStrikerStats.runs} (${nonStrikerStats.balls})'
                      : null,
                  onTap: () => _selectPlayer(
                    roleLabel: 'Non-Striker',
                    squad: squad,
                    onSelected: (id, name) => setState(() {
                      _nonStrikerId = id;
                      _nonStrikerName = name;
                    }),
                  ),
                ),
                _ActivePlayerRow(
                  label: 'Bowler',
                  name: _bowlerName ?? 'Select Bowler',
                  statsText: bowlerStats != null
                      ? '${bowlerStats.oversString}-${bowlerStats.maidens}-${bowlerStats.runsConceded}-${bowlerStats.wickets}'
                      : null,
                  onTap: () => _selectPlayer(
                    roleLabel: 'Bowler',
                    squad: squad,
                    onSelected: (id, name) => setState(() {
                      _bowlerId = id;
                      _bowlerName = name;
                    }),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: 2,
                  ),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () {
                        setState(() {
                          final tid = _strikerId;
                          final tname = _strikerName;
                          _strikerId = _nonStrikerId;
                          _strikerName = _nonStrikerName;
                          _nonStrikerId = tid;
                          _nonStrikerName = tname;
                        });
                      },
                      icon: const Icon(Icons.swap_horiz_rounded),
                      label: const Text('Swap Strike'),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),

            // Extras Selector
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: ExtraType.values.map((extra) {
                return ChoiceChip(
                  label: Text(extra.label),
                  selected: _selectedExtra == extra,
                  onSelected: (_) => setState(() => _selectedExtra = extra),
                );
              }).toList(),
            ),
            const SizedBox(height: AppSpacing.sm),

            // Fast Run Pad (0,1,2,3,4,6,5,OUT)
            GridView.count(
              crossAxisCount: 4,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.4,
              children: [
                for (final r in [0, 1, 2, 3, 4, 6, 5])
                  FilledButton(
                    onPressed: _isRecording
                        ? null
                        : () => _recordBall(
                              runs: r,
                              computed: activeState,
                              inningsEvents: activeEvents,
                            ),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(52, 52),
                      backgroundColor: r == 4 || r == 6
                          ? AppColors.goldPrimary
                          : AppColors.navyPrimary,
                      foregroundColor:
                          r == 4 || r == 6 ? AppColors.navyDeep : Colors.white,
                    ),
                    child: Text(
                      '$r',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                FilledButton(
                  onPressed: _isRecording
                      ? null
                      : () => _recordWicket(
                            computed: activeState,
                            inningsEvents: activeEvents,
                            squad: squad,
                          ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(52, 52),
                    backgroundColor: AppColors.error,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text(
                    'OUT',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),

            // Undo & Innings Controls
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isRecording || activeEvents.isEmpty
                        ? null
                        : () => _undoLastBall(
                              computed: activeState,
                              inningsEvents: activeEvents,
                            ),
                    icon: const Icon(Icons.undo_rounded),
                    label: const Text('Undo Last Ball'),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                if (_activeInnings == 1 && inn2Config == null)
                  Expanded(
                    child: FilledButton(
                      onPressed: () => _startInningsDialog(
                        context,
                        inningsNumber: 2,
                        target: inn1State.totalRuns + 1,
                      ),
                      child: const Text('Start 2nd Inn'),
                    ),
                  )
                else if (inn2State != null)
                  Expanded(
                    child: FilledButton(
                      onPressed: () => _publishMatchDialog(
                        inn1: inn1State,
                        inn2: inn2State,
                        squad: squad,
                      ),
                      child: const Text('Publish Result'),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showDeliveryHistorySheet({
    required List<DeliveryEvent> events,
    required List<PlayerProfile> squad,
  }) async {
    final reversed = [...events]
      ..sort((a, b) => b.sequenceNumber.compareTo(a.sequenceNumber));

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        top: false,
        child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.92,
        builder: (ctx, scrollCtrl) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Innings $_activeInnings Delivery History',
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.separated(
                controller: scrollCtrl,
                itemCount: reversed.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (ctx, index) {
                  final e = reversed[index];
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor: e.isWicket
                          ? AppColors.error
                          : AppColors.navyPrimary,
                      foregroundColor: Colors.white,
                      child: Text(
                        e.shortBadge,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    title: Text(
                      '#${e.sequenceNumber} • ${e.strikerName} vs ${e.bowlerName}',
                    ),
                    subtitle: Text(
                      e.isWicket
                          ? 'OUT (${e.dismissalType?.label ?? "Wicket"}: ${e.dismissedBatterName ?? e.strikerName}${e.fielderName != null ? " • ${e.fielderName}" : ""})'
                          : '${e.totalRunsOnBall} run(s) (${e.extraType.label})',
                    ),
                    trailing: IconButton(
                      tooltip: 'Correct delivery',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () async {
                        Navigator.of(ctx).pop();
                        await _showEditDeliveryDialog(e, squad);
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }

  Future<void> _showEditDeliveryDialog(
    DeliveryEvent original,
    List<PlayerProfile> squad,
  ) async {
    int runsOffBat = original.runsOffBat;
    ExtraType extraType = original.extraType;
    int extraRuns = original.extraRuns;
    bool isWicket = original.isWicket;
    DismissalType dismissalType =
        original.dismissalType ?? DismissalType.caught;
    PlayerProfile? selectedFielder = original.fielderId != null
        ? squad.where((p) => p.id == original.fielderId).firstOrNull
        : null;
    var customFielder =
        selectedFielder == null ? (original.fielderName ?? '') : '';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Correct Ball #${original.sequenceNumber}'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 380,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<int>(
                    initialValue: runsOffBat,
                    decoration:
                        const InputDecoration(labelText: 'Runs off Bat'),
                    items: [0, 1, 2, 3, 4, 5, 6]
                        .map(
                          (r) => DropdownMenuItem(value: r, child: Text('$r')),
                        )
                        .toList(),
                    onChanged: (v) =>
                        setDialogState(() => runsOffBat = v ?? 0),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  DropdownButtonFormField<ExtraType>(
                    initialValue: extraType,
                    decoration: const InputDecoration(labelText: 'Extra Type'),
                    items: ExtraType.values
                        .map(
                          (e) =>
                              DropdownMenuItem(value: e, child: Text(e.label)),
                        )
                        .toList(),
                    onChanged: (v) => setDialogState(
                      () => extraType = v ?? ExtraType.none,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  DropdownButtonFormField<int>(
                    initialValue: extraRuns,
                    decoration: const InputDecoration(labelText: 'Extra Runs'),
                    items: [0, 1, 2, 3, 4, 5, 6]
                        .map(
                          (r) => DropdownMenuItem(value: r, child: Text('$r')),
                        )
                        .toList(),
                    onChanged: (v) => setDialogState(() => extraRuns = v ?? 0),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Wicket on this ball'),
                    value: isWicket,
                    onChanged: (v) => setDialogState(() => isWicket = v),
                  ),
                  if (isWicket) ...[
                    DropdownButtonFormField<DismissalType>(
                      initialValue: dismissalType,
                      decoration:
                          const InputDecoration(labelText: 'Dismissal Type'),
                      items: DismissalType.values
                          .map(
                            (d) => DropdownMenuItem(
                              value: d,
                              child: Text(d.label),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setDialogState(
                        () => dismissalType = v ?? DismissalType.caught,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    DropdownButtonFormField<PlayerProfile?>(
                      initialValue: selectedFielder,
                      decoration: const InputDecoration(
                        labelText: 'Squad Fielder (optional)',
                      ),
                      items: [
                        const DropdownMenuItem<PlayerProfile?>(
                          value: null,
                          child: Text('None / Opposition / Custom'),
                        ),
                        ...squad.map(
                          (p) => DropdownMenuItem<PlayerProfile?>(
                            value: p,
                            child: Text(
                              '#${p.formattedJerseyNumber} ${p.displayName}',
                            ),
                          ),
                        ),
                      ],
                      onChanged: (v) =>
                          setDialogState(() => selectedFielder = v),
                    ),
                    if (selectedFielder == null) ...[
                      const SizedBox(height: AppSpacing.sm),
                      TextFormField(
                        initialValue: customFielder,
                        onChanged: (v) => customFielder = v,
                        decoration: const InputDecoration(
                          labelText: 'Custom / Opposition Fielder Name',
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Save Correction'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;
    final trimmedFielder = customFielder.trim();

    final corrected = DeliveryEvent(
      id: original.id,
      matchId: original.matchId,
      inningsNumber: original.inningsNumber,
      sequenceNumber: original.sequenceNumber,
      strikerId: original.strikerId,
      strikerName: original.strikerName,
      nonStrikerId: original.nonStrikerId,
      nonStrikerName: original.nonStrikerName,
      bowlerId: original.bowlerId,
      bowlerName: original.bowlerName,
      runsOffBat: runsOffBat,
      extraType: extraType,
      extraRuns: extraRuns,
      isWicket: isWicket,
      dismissalType: isWicket ? dismissalType : null,
      dismissedBatterId:
          isWicket ? (original.dismissedBatterId ?? original.strikerId) : null,
      dismissedBatterName: isWicket
          ? (original.dismissedBatterName ?? original.strikerName)
          : null,
      fielderId: isWicket ? selectedFielder?.id : null,
      fielderName: isWicket
          ? (selectedFielder?.displayName ??
              (trimmedFielder.isEmpty ? null : trimmedFielder))
          : null,
      createdAt: original.createdAt,
    );

    await ref
        .read(matchScoringProvider(widget.match.id).notifier)
        .correctDelivery(corrected);
  }
}

class _ActivePlayerRow extends StatelessWidget {
  const _ActivePlayerRow({
    required this.label,
    required this.name,
    required this.onTap,
    this.statsText,
  });

  final String label;
  final String name;
  final String? statsText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 2,
      ),
      title: Text(label, style: Theme.of(context).textTheme.bodySmall),
      subtitle: Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (statsText != null) ...[
            Text(
              statsText!,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: AppColors.goldPrimary,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 6),
          ],
          const Icon(Icons.edit_outlined, size: 18),
        ],
      ),
      onTap: onTap,
    );
  }
}
