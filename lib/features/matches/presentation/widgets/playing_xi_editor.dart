import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/editorial_components.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../players/domain/player_profile.dart';

/// Immutable draft state for a match's Playing XI, batting order, roles, and substitutes.
class PlayingXiDraft {
  const PlayingXiDraft({
    this.playingXiIds = const [],
    this.substituteIds = const [],
    this.captainId,
    this.wicketkeeperId,
  });

  /// Initial suggested 10-name batting order (intentionally 10 names, never
  /// inventing an 11th player).
  static const List<String> suggestedBattingOrderNames = [
    'RETHICK',
    'G K',
    'KANTH',
    'AK',
    'NAVEE',
    'HARI',
    'AADHAVAN',
    'NAVEEN M S',
    'VARSHAN',
    'HEMANTH',
  ];

  final List<String> playingXiIds;
  final List<String> substituteIds;
  final String? captainId;
  final String? wicketkeeperId;

  bool get isValidXi =>
      playingXiIds.length == 11 && playingXiIds.toSet().length == 11;

  String? get validationMessage {
    if (playingXiIds.length < 11) {
      return 'Select ${11 - playingXiIds.length} more player(s) to complete the 11-player Playing XI (${playingXiIds.length}/11).';
    }
    if (playingXiIds.length > 11) {
      return 'Playing XI cannot exceed 11 players.';
    }
    if (playingXiIds.toSet().length != playingXiIds.length) {
      return 'Duplicate players are not allowed in the Playing XI.';
    }
    return null;
  }

  /// Prefills the suggested batting order from [roster] where names match,
  /// without inventing missing players or auto-filling an 11th player.
  factory PlayingXiDraft.suggestedFromRoster(List<PlayerProfile> roster) {
    final selectedIds = <String>[];
    for (final target in suggestedBattingOrderNames) {
      final upper = target.toUpperCase();
      final match = roster
          .where(
            (p) =>
                p.isActive &&
                !selectedIds.contains(p.id) &&
                (p.jerseyName.toUpperCase() == upper ||
                    p.fullName.toUpperCase() == upper),
          )
          .firstOrNull;
      if (match != null) {
        selectedIds.add(match.id);
      }
    }

    final defaultCaptain = selectedIds.contains('p_ak_33')
        ? 'p_ak_33'
        : (selectedIds.isNotEmpty ? selectedIds.first : null);
    final defaultWk = selectedIds.contains('p_hari_01')
        ? 'p_hari_01'
        : roster
            .where(
              (p) =>
                  selectedIds.contains(p.id) &&
                  p.primaryRole.toLowerCase().contains('wicketkeeper'),
            )
            .firstOrNull
            ?.id;

    return PlayingXiDraft(
      playingXiIds: selectedIds,
      substituteIds: const [],
      captainId: defaultCaptain,
      wicketkeeperId: defaultWk,
    );
  }

  PlayingXiDraft copyWith({
    List<String>? playingXiIds,
    List<String>? substituteIds,
    String? captainId,
    bool clearCaptain = false,
    String? wicketkeeperId,
    bool clearWicketkeeper = false,
  }) {
    return PlayingXiDraft(
      playingXiIds: playingXiIds ?? this.playingXiIds,
      substituteIds: substituteIds ?? this.substituteIds,
      captainId: clearCaptain ? null : (captainId ?? this.captainId),
      wicketkeeperId:
          clearWicketkeeper ? null : (wicketkeeperId ?? this.wicketkeeperId),
    );
  }
}

/// Reusable Playing XI, batting-order, captain, wicketkeeper, and substitutes editor.
class PlayingXiEditor extends StatefulWidget {
  const PlayingXiEditor({
    super.key,
    required this.roster,
    required this.draft,
    required this.onChanged,
    this.readOnly = false,
  });

  final List<PlayerProfile> roster;
  final PlayingXiDraft draft;
  final ValueChanged<PlayingXiDraft> onChanged;
  final bool readOnly;

  @override
  State<PlayingXiEditor> createState() => _PlayingXiEditorState();
}

class _PlayingXiEditorState extends State<PlayingXiEditor> {
  String _searchQuery = '';

  void _showNotice(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg)),
    );
  }

  void _addToXi(PlayerProfile player) {
    if (widget.readOnly) return;
    if (widget.draft.playingXiIds.contains(player.id)) {
      _showNotice('${player.displayName} is already in the Playing XI.');
      return;
    }
    if (widget.draft.playingXiIds.length >= 11) {
      _showNotice(
        'Playing XI is full (11/11). Remove a player or add as a substitute.',
      );
      return;
    }
    final nextXi = [...widget.draft.playingXiIds, player.id];
    final nextSubs =
        widget.draft.substituteIds.where((id) => id != player.id).toList();
    widget.onChanged(
      widget.draft.copyWith(
        playingXiIds: nextXi,
        substituteIds: nextSubs,
      ),
    );
  }

  void _removeFromXi(String playerId) {
    if (widget.readOnly) return;
    final nextXi =
        widget.draft.playingXiIds.where((id) => id != playerId).toList();
    widget.onChanged(
      widget.draft.copyWith(
        playingXiIds: nextXi,
        clearCaptain: widget.draft.captainId == playerId,
        clearWicketkeeper: widget.draft.wicketkeeperId == playerId,
      ),
    );
  }

  void _addSubstitute(PlayerProfile player) {
    if (widget.readOnly) return;
    if (widget.draft.playingXiIds.contains(player.id)) {
      _showNotice('${player.displayName} is already in the Playing XI.');
      return;
    }
    if (widget.draft.substituteIds.contains(player.id)) return;
    widget.onChanged(
      widget.draft.copyWith(
        substituteIds: [...widget.draft.substituteIds, player.id],
      ),
    );
  }

  void _removeSubstitute(String playerId) {
    if (widget.readOnly) return;
    widget.onChanged(
      widget.draft.copyWith(
        substituteIds:
            widget.draft.substituteIds.where((id) => id != playerId).toList(),
      ),
    );
  }

  void _reorderXiItem(int oldIndex, int newIndex) {
    if (widget.readOnly) return;
    final list = [...widget.draft.playingXiIds];
    final item = list.removeAt(oldIndex);
    list.insert(newIndex, item);
    widget.onChanged(widget.draft.copyWith(playingXiIds: list));
  }

  void _moveUp(int index) {
    if (widget.readOnly || index <= 0) return;
    _reorderXiItem(index, index - 1);
  }

  void _moveDown(int index) {
    if (widget.readOnly || index >= widget.draft.playingXiIds.length - 1) {
      return;
    }
    _reorderXiItem(index, index + 1);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final byId = {for (final p in widget.roster) p.id: p};
    final xiCount = widget.draft.playingXiIds.length;
    final isComplete = widget.draft.isValidXi;

    final query = _searchQuery.trim().toLowerCase();
    final availableRoster = widget.roster.where((p) {
      if (!p.isActive) return false;
      final alreadySelected = widget.draft.playingXiIds.contains(p.id) ||
          widget.draft.substituteIds.contains(p.id);
      if (alreadySelected) return false;
      if (query.isEmpty) return true;
      return p.fullName.toLowerCase().contains(query) ||
          p.jerseyName.toLowerCase().contains(query) ||
          p.jerseyNumber.toString().contains(query) ||
          p.formattedJerseyNumber.contains(query);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Progress Header
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: AppColors.navyPrimary,
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            border: Border.all(
              color: isComplete
                  ? AppColors.success
                  : AppColors.goldPrimary.withValues(alpha: 0.5),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$xiCount / 11 SELECTED',
                      style: theme.textTheme.headlineMedium?.copyWith(
                        color: Colors.white,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isComplete
                          ? 'Playing XI ready • Drag or use arrows to set batting order'
                          : 'Select ${11 - xiCount} more player(s) from the roster below',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isComplete
                            ? AppColors.goldBright
                            : Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
              if (!widget.readOnly)
                TextButton(
                  onPressed: () {
                    widget.onChanged(
                      PlayingXiDraft.suggestedFromRoster(widget.roster),
                    );
                  },
                  child: const Text(
                    'Prefill',
                    style: TextStyle(color: AppColors.goldBright),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // Selected Batting Order (1..11)
        const EditorialSectionHeader(
          title: 'Batting Order & Playing XI',
          subtitle: 'Tap C (Captain) or WK (Wicketkeeper) to assign roles',
        ),
        const SizedBox(height: AppSpacing.xs),
        if (widget.draft.playingXiIds.isEmpty)
          EditorialSurfaceGroup(
            children: const [
              Padding(
                padding: EdgeInsets.all(AppSpacing.md),
                child: Text(
                  'No players selected yet. Add 11 players from the roster below.',
                ),
              ),
            ],
          )
        else
          Material(
            color: theme.brightness == Brightness.dark
                ? AppColors.darkSurface
                : AppColors.lightSurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              side: BorderSide(
                color: theme.brightness == Brightness.dark
                    ? AppColors.darkBorder
                    : AppColors.lightBorder,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: widget.draft.playingXiIds.length,
              onReorderItem: _reorderXiItem,
              itemBuilder: (context, index) {
                final id = widget.draft.playingXiIds[index];
                final player = byId[id];
                final isCaptain = widget.draft.captainId == id;
                final isWk = widget.draft.wicketkeeperId == id;

                return Container(
                  key: ValueKey('xi_$id'),
                  decoration: BoxDecoration(
                    border: index > 0
                        ? Border(
                            top: BorderSide(
                              color: theme.brightness == Brightness.dark
                                  ? AppColors.darkBorder
                                  : AppColors.lightBorder,
                            ),
                          )
                        : null,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: 6,
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 24,
                          child: Text(
                            '${index + 1}',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: AppColors.goldPrimary,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        if (player != null) ...[
                          JerseyBadge(
                            jerseyNumber: player.jerseyNumber,
                            compact: true,
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                player?.displayName ?? id,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                player?.primaryRole ?? 'Player',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        _RoleTagButton(
                          label: 'C',
                          selected: isCaptain,
                          enabled: !widget.readOnly,
                          onTap: () => widget.onChanged(
                            widget.draft.copyWith(
                              captainId: id,
                              clearCaptain: isCaptain,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        _RoleTagButton(
                          label: 'WK',
                          selected: isWk,
                          enabled: !widget.readOnly,
                          onTap: () => widget.onChanged(
                            widget.draft.copyWith(
                              wicketkeeperId: id,
                              clearWicketkeeper: isWk,
                            ),
                          ),
                        ),
                        if (!widget.readOnly) ...[
                          IconButton(
                            tooltip: 'Move up',
                            visualDensity: VisualDensity.compact,
                            onPressed:
                                index == 0 ? null : () => _moveUp(index),
                            icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                          ),
                          IconButton(
                            tooltip: 'Move down',
                            visualDensity: VisualDensity.compact,
                            onPressed:
                                index == widget.draft.playingXiIds.length - 1
                                    ? null
                                    : () => _moveDown(index),
                            icon: const Icon(
                              Icons.arrow_downward_rounded,
                              size: 18,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Remove from XI',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _removeFromXi(id),
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: AppColors.error,
                            ),
                          ),
                          ReorderableDragStartListener(
                            index: index,
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 4),
                              child: Icon(Icons.drag_handle_rounded, size: 20),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

        const SizedBox(height: AppSpacing.md),

        // Substitutes Section
        EditorialSectionHeader(
          title: 'Substitutes (${widget.draft.substituteIds.length})',
        ),
        const SizedBox(height: AppSpacing.xs),
        if (widget.draft.substituteIds.isEmpty)
          Text(
            'No substitutes selected.',
            style: theme.textTheme.bodySmall,
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: widget.draft.substituteIds.map((id) {
              final p = byId[id];
              final label = p != null
                  ? '${p.displayName} (#${p.formattedJerseyNumber})'
                  : id;
              return InputChip(
                label: Text(label),
                onDeleted:
                    widget.readOnly ? null : () => _removeSubstitute(id),
              );
            }).toList(),
          ),

        if (!widget.readOnly) ...[
          const SizedBox(height: AppSpacing.lg),
          const EditorialSectionHeader(
            title: 'Available Roster',
            subtitle: 'Search by name, jersey name, or #number',
          ),
          const SizedBox(height: AppSpacing.xs),
          TextField(
            onChanged: (v) => setState(() => _searchQuery = v),
            decoration: const InputDecoration(
              hintText: 'Search squad to add to XI or Subs...',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (availableRoster.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Text(
                query.isEmpty
                    ? 'All active squad members are assigned.'
                    : 'No matching available players.',
                style: theme.textTheme.bodySmall,
              ),
            )
          else
            EditorialSurfaceGroup(
              children: availableRoster.map((p) {
                return ListTile(
                  dense: true,
                  leading: JerseyBadge(
                    jerseyNumber: p.jerseyNumber,
                    compact: true,
                  ),
                  title: Text(
                    p.displayName,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text('${p.jerseyName} • ${p.primaryRole}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      OutlinedButton(
                        onPressed: () => _addSubstitute(p),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          minimumSize: const Size(48, 36),
                        ),
                        child: const Text('Sub'),
                      ),
                      const SizedBox(width: 6),
                      FilledButton(
                        onPressed: () => _addToXi(p),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          minimumSize: const Size(56, 36),
                        ),
                        child: const Text('Add XI'),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
        ],
      ],
    );
  }
}

class _RoleTagButton extends StatelessWidget {
  const _RoleTagButton({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.goldPrimary
              : AppColors.navySurface.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: selected ? AppColors.goldPrimary : Colors.transparent,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: selected ? AppColors.navyDeep : null,
          ),
        ),
      ),
    );
  }
}
