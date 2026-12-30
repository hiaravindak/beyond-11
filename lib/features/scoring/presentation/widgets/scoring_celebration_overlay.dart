import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/delivery_event.dart';
import '../providers/scoring_providers.dart';

enum ScoringCelebrationKind {
  four('FOUR!', 'CRACKING BOUNDARY'),
  six('SIX!', 'MAXIMUM HIT'),
  wicket('WICKET!', 'BIG BREAKTHROUGH'),
  hatTrick('HAT-TRICK!', 'THREE IN THREE!');

  const ScoringCelebrationKind(this.headline, this.subtitle);
  final String headline;
  final String subtitle;
}

class ScoringCelebrationEvent {
  const ScoringCelebrationEvent({
    required this.eventId,
    required this.kind,
    required this.playerLabel,
  });

  final String eventId;
  final ScoringCelebrationKind kind;
  final String playerLabel;
}

/// Pure celebration detector for a newly arrived [DeliveryEvent] within its
/// innings, ordered ascending by `sequenceNumber`.
ScoringCelebrationEvent? detectCelebrationEvent(
  List<DeliveryEvent> orderedInningsEvents,
  DeliveryEvent latest,
) {
  if (latest.isWicket) {
    final creditsBowler = latest.dismissalType?.creditsBowler ?? true;
    if (creditsBowler) {
      final bowlerBalls = orderedInningsEvents
          .where(
            (e) =>
                e.inningsNumber == latest.inningsNumber &&
                e.bowlerId == latest.bowlerId &&
                e.sequenceNumber <= latest.sequenceNumber &&
                e.extraType != ExtraType.wide &&
                e.extraType != ExtraType.noBall,
          )
          .toList()
        ..sort((a, b) => a.sequenceNumber.compareTo(b.sequenceNumber));

      if (bowlerBalls.length >= 3) {
        final lastThree = bowlerBalls.sublist(bowlerBalls.length - 3);
        final isHatTrick = lastThree.every(
          (e) => e.isWicket && (e.dismissalType?.creditsBowler ?? true),
        );
        if (isHatTrick) {
          return ScoringCelebrationEvent(
            eventId: latest.id,
            kind: ScoringCelebrationKind.hatTrick,
            playerLabel: latest.bowlerName,
          );
        }
      }
    }

    return ScoringCelebrationEvent(
      eventId: latest.id,
      kind: ScoringCelebrationKind.wicket,
      playerLabel: latest.dismissedBatterName ?? latest.strikerName,
    );
  }

  if (latest.runsOffBat == 6) {
    return ScoringCelebrationEvent(
      eventId: latest.id,
      kind: ScoringCelebrationKind.six,
      playerLabel: latest.strikerName,
    );
  }

  if (latest.runsOffBat == 4) {
    return ScoringCelebrationEvent(
      eventId: latest.id,
      kind: ScoringCelebrationKind.four,
      playerLabel: latest.strikerName,
    );
  }

  return null;
}

/// Overlays a 3-second fade-in/fade-out celebration for live scoring viewers
/// watching [matchId] without triggering on historical/initial loads or undo.
class LiveScoringCelebrationLayer extends ConsumerStatefulWidget {
  const LiveScoringCelebrationLayer({
    super.key,
    required this.matchId,
    required this.enabled,
    required this.child,
  });

  final String matchId;
  final bool enabled;
  final Widget child;

  @override
  ConsumerState<LiveScoringCelebrationLayer> createState() =>
      _LiveScoringCelebrationLayerState();
}

class _LiveScoringCelebrationLayerState
    extends ConsumerState<LiveScoringCelebrationLayer> {
  final Set<String> _seenIds = <String>{};
  bool _seeded = false;
  ScoringCelebrationEvent? _activeCelebration;
  bool _visible = false;
  Timer? _fadeOutTimer;
  Timer? _clearTimer;

  @override
  void dispose() {
    _fadeOutTimer?.cancel();
    _clearTimer?.cancel();
    super.dispose();
  }

  void _handleEvents(List<DeliveryEvent> events) {
    if (!widget.enabled) return;

    final currentIds = events.map((e) => e.id).toSet();
    // Prune undone events so re-recorded deliveries can still celebrate.
    _seenIds.removeWhere((id) => !currentIds.contains(id));

    if (!_seeded) {
      _seenIds.addAll(currentIds);
      _seeded = true;
      return;
    }

    final unseen = events.where((e) => !_seenIds.contains(e.id)).toList()
      ..sort((a, b) => a.sequenceNumber.compareTo(b.sequenceNumber));
    if (unseen.isEmpty) return;

    _seenIds.addAll(unseen.map((e) => e.id));
    // Only celebrate the most recent new event to avoid stacked overlays on reconnect.
    final latest = unseen.last;
    final inningsEvents = events
        .where((e) => e.inningsNumber == latest.inningsNumber)
        .toList()
      ..sort((a, b) => a.sequenceNumber.compareTo(b.sequenceNumber));

    final celebration = detectCelebrationEvent(inningsEvents, latest);
    if (celebration != null && mounted) {
      _showCelebration(celebration);
    }
  }

  void _showCelebration(ScoringCelebrationEvent celebration) {
    _fadeOutTimer?.cancel();
    _clearTimer?.cancel();
    setState(() {
      _activeCelebration = celebration;
      _visible = true;
    });

    _fadeOutTimer = Timer(const Duration(milliseconds: 2600), () {
      if (!mounted) return;
      setState(() => _visible = false);
    });
    _clearTimer = Timer(const Duration(milliseconds: 3000), () {
      if (!mounted) return;
      setState(() => _activeCelebration = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.enabled) {
      final initial = ref.read(remoteDeliveriesProvider(widget.matchId)).value;
      if (!_seeded && initial != null) {
        _seenIds.addAll(initial.map((e) => e.id));
        _seeded = true;
      }

      ref.listen<AsyncValue<List<DeliveryEvent>>>(
        remoteDeliveriesProvider(widget.matchId),
        (_, next) {
          final events = next.value;
          if (events != null) {
            _handleEvents(events);
          }
        },
      );
    }

    final active = _activeCelebration;

    return Stack(
      children: [
        widget.child,
        if (active != null)
          Positioned(
            top: AppSpacing.md,
            left: AppSpacing.md,
            right: AppSpacing.md,
            child: IgnorePointer(
              child: SafeArea(
                bottom: false,
                child: Center(
                  child: AnimatedOpacity(
                    opacity: _visible ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 350),
                    curve: Curves.easeOut,
                    child: _CelebrationBanner(event: active),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _CelebrationBanner extends StatelessWidget {
  const _CelebrationBanner({required this.event});

  final ScoringCelebrationEvent event;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isWicketOrHatTrick = event.kind == ScoringCelebrationKind.wicket ||
        event.kind == ScoringCelebrationKind.hatTrick;
    final accent = isWicketOrHatTrick ? AppColors.error : AppColors.goldBright;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          decoration: BoxDecoration(
            color: AppColors.navyPrimary,
            borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
            border: Border.all(color: accent, width: 1.6),
            boxShadow: const [
              BoxShadow(
                color: Colors.black38,
                blurRadius: 16,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              Icon(
                isWicketOrHatTrick
                    ? Icons.local_fire_department_rounded
                    : Icons.sports_cricket_rounded,
                color: accent,
                size: 32,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.kind.headline,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: accent,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.4,
                      ),
                    ),
                    Text(
                      '${event.kind.subtitle} • ${event.playerLabel}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
