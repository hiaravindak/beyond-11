import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../matches/domain/cricket_match.dart';
import '../../../players/presentation/providers/player_providers.dart';
import '../../../scoring/presentation/providers/scoring_providers.dart';
import '../../data/card_export_service.dart';
import '../../data/performance_card_repository.dart';
import '../../domain/performance_card_data.dart';
import '../widgets/performance_card_canvas.dart';

class MatchPerformanceCardsScreen extends ConsumerWidget {
  const MatchPerformanceCardsScreen({super.key, required this.match});

  final CricketMatch match;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final squad = ref.watch(playersListProvider).value ?? const [];
    final deliveries = ref.watch(matchScoringProvider(match.id)).events;
    final isAdmin = ref.watch(isSuperAdminProvider);
    final archived =
        ref.watch(archivedMatchCardsProvider(match.id)).value ?? const [];
    final archivedIds = archived.map((c) => c.id).toSet();

    final cards = PerformanceCardGenerator.generateForMatch(
      match: match,
      squad: squad,
      deliveries: deliveries,
    );

    return Scaffold(
      appBar: AppBar(title: Text('Performance Cards • ${match.opponent}')),
      body: SafeArea(
        top: false,
        child: cards.isEmpty
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(AppSpacing.lg),
                  child: Text(
                    'Performance cards are generated automatically once the match is completed and published.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.all(AppSpacing.md),
                itemCount: cards.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(height: AppSpacing.md),
                itemBuilder: (context, index) {
                  final card = cards[index];
                  return _PerformanceCardPreviewTile(
                    card: card,
                    isAdmin: isAdmin,
                    isArchived: archivedIds.contains(card.cardId),
                  );
                },
              ),
      ),
    );
  }
}

class _PerformanceCardPreviewTile extends ConsumerStatefulWidget {
  const _PerformanceCardPreviewTile({
    required this.card,
    required this.isAdmin,
    required this.isArchived,
  });

  final PerformanceCardData card;
  final bool isAdmin;
  final bool isArchived;

  @override
  ConsumerState<_PerformanceCardPreviewTile> createState() =>
      _PerformanceCardPreviewTileState();
}

class _PerformanceCardPreviewTileState
    extends ConsumerState<_PerformanceCardPreviewTile> {
  final _boundaryKey = GlobalKey();
  bool _exporting = false;

  Future<void> _download() async {
    setState(() => _exporting = true);
    try {
      final bytes = await CardExportService.capturePngBytes(_boundaryKey);
      final path = await CardExportService.savePngToDevice(
        bytes: bytes,
        fileName: '${widget.card.cardId}.png',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Saved 1080×1350 PNG to $path')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _share() async {
    setState(() => _exporting = true);
    try {
      final bytes = await CardExportService.capturePngBytes(_boundaryKey);
      await CardExportService.shareCard(
        bytes: bytes,
        fileName: '${widget.card.cardId}.png',
        shareText:
            '${widget.card.type.awardTitle}: ${widget.card.player.fullName} (#${widget.card.player.jerseyNumber}) • BEYOND 11 vs ${widget.card.match.opponent}',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Share failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _archive() async {
    setState(() => _exporting = true);
    try {
      final bytes = await CardExportService.capturePngBytes(_boundaryKey);
      await ref.read(performanceCardRepositoryProvider).archiveCard(
            card: widget.card,
            pngBytes: bytes,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Archived to BEYOND 11 Cloud.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Archive failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: 1080 / 1350,
            child: FittedBox(
              fit: BoxFit.contain,
              child: RepaintBoundary(
                key: _boundaryKey,
                child: PerformanceCardCanvas(data: widget.card),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _exporting ? null : _download,
                    icon: const Icon(Icons.download_rounded),
                    label: const Text('Save PNG'),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _exporting ? null : _share,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.goldPrimary,
                      foregroundColor: AppColors.navyDeep,
                    ),
                    icon: const Icon(Icons.share_rounded),
                    label: const Text('Share'),
                  ),
                ),
                if (widget.isAdmin) ...[
                  const SizedBox(width: AppSpacing.sm),
                  IconButton.filledTonal(
                    tooltip: widget.isArchived
                        ? 'Archived (re-upload)'
                        : 'Archive to Cloud',
                    onPressed: _exporting ? null : _archive,
                    icon: Icon(
                      widget.isArchived
                          ? Icons.cloud_done_rounded
                          : Icons.cloud_upload_outlined,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
