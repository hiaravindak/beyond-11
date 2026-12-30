import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/editorial_components.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../players/domain/player_profile.dart';
import '../../../players/presentation/providers/player_providers.dart';
import '../../domain/cricket_match.dart';
import '../providers/match_providers.dart';
import '../widgets/playing_xi_editor.dart';

class CreateEditMatchScreen extends ConsumerStatefulWidget {
  const CreateEditMatchScreen({super.key, this.existing});

  final CricketMatch? existing;

  @override
  ConsumerState<CreateEditMatchScreen> createState() =>
      _CreateEditMatchScreenState();
}

class _CreateEditMatchScreenState extends ConsumerState<CreateEditMatchScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _opponentCtrl;
  late final TextEditingController _venueCtrl;
  late final TextEditingController _oversCtrl;
  late final TextEditingController _notesCtrl;
  final _oppPlayerCtrl = TextEditingController();

  late DateTime _matchDate;
  late MatchFormat _format;
  late MatchStatus _status;

  int _step = 0; // 0: Info, 1: Playing XI & Scorer, 2: Preview
  late PlayingXiDraft _xiDraft;
  late List<String> _opponentPlayers;
  String? _opponentCaptain;
  String? _opponentWicketkeeper;
  String? _assignedScorerId;
  String? _backupScorerId;
  bool _prefilledSuggested = false;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _titleCtrl = TextEditingController(text: e?.title ?? 'Weekend Friendly');
    _opponentCtrl = TextEditingController(text: e?.opponent ?? '');
    _venueCtrl = TextEditingController(text: e?.venue ?? '');
    _format = e?.format ?? MatchFormat.overs20;
    _oversCtrl = TextEditingController(
      text: (e?.overs ?? _format.defaultOvers).toString(),
    );
    _notesCtrl = TextEditingController(text: e?.matchNotes ?? '');
    _matchDate = e?.matchDate ?? DateTime.now().add(const Duration(days: 2));
    _status = e?.status ?? MatchStatus.upcoming;
    _xiDraft = PlayingXiDraft(
      playingXiIds: e?.playingXiIds ?? const [],
      substituteIds: e?.substituteIds ?? const [],
      captainId: e?.captainId,
      wicketkeeperId: e?.wicketkeeperId,
    );
    _opponentPlayers = List<String>.from(e?.opponentPlayers ?? const []);
    _opponentCaptain = e?.opponentCaptain;
    _opponentWicketkeeper = e?.opponentWicketkeeper;
    _assignedScorerId = e?.assignedScorerId;
    _backupScorerId = e?.backupScorerId;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _opponentCtrl.dispose();
    _venueCtrl.dispose();
    _oversCtrl.dispose();
    _notesCtrl.dispose();
    _oppPlayerCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _matchDate,
      firstDate: DateTime(2025),
      lastDate: DateTime(2030),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_matchDate),
    );
    if (!mounted) return;
    setState(() {
      _matchDate = DateTime(
        date.year,
        date.month,
        date.day,
        time?.hour ?? _matchDate.hour,
        time?.minute ?? _matchDate.minute,
      );
    });
  }

  void _nextStep() {
    if (_step == 0) {
      if (!(_formKey.currentState?.validate() ?? false)) return;
    }
    setState(() => _step = (_step + 1).clamp(0, 2));
  }

  Future<void> _submit() async {
    final user = ref.read(authStateProvider).value;
    if (user == null) return;

    final overs = int.tryParse(_oversCtrl.text.trim()) ?? _format.defaultOvers;
    final ctrl = ref.read(matchControllerProvider.notifier);
    final roster = ref.read(playersListProvider).value ?? const [];
    final assignedUserId = roster
        .where((p) => p.id == _assignedScorerId)
        .firstOrNull
        ?.userId;
    final backupUserId =
        roster.where((p) => p.id == _backupScorerId).firstOrNull?.userId;
    final notes =
        _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim();

    final ok = _isEditing
        ? await ctrl.updateMatch(
            matchId: widget.existing!.id,
            title: _titleCtrl.text,
            opponent: _opponentCtrl.text,
            venue: _venueCtrl.text,
            matchDate: _matchDate,
            format: _format,
            overs: overs,
            status: _status,
            tossWinner: widget.existing!.tossWinner,
            tossDecision: widget.existing!.tossDecision,
            playingXiIds: _xiDraft.playingXiIds,
            substituteIds: _xiDraft.substituteIds,
            captainId: _xiDraft.captainId,
            wicketkeeperId: _xiDraft.wicketkeeperId,
            opponentPlayers: _opponentPlayers,
            opponentCaptain: _opponentCaptain,
            opponentWicketkeeper: _opponentWicketkeeper,
            matchNotes: notes,
            assignedScorerId: _assignedScorerId,
            assignedScorerUserId: assignedUserId,
            backupScorerId: _backupScorerId,
            backupScorerUserId: backupUserId,
          )
        : await ctrl.createMatch(
            title: _titleCtrl.text,
            opponent: _opponentCtrl.text,
            venue: _venueCtrl.text,
            matchDate: _matchDate,
            format: _format,
            overs: overs,
            createdBy: user.uid,
            playingXiIds: _xiDraft.playingXiIds,
            substituteIds: _xiDraft.substituteIds,
            captainId: _xiDraft.captainId,
            wicketkeeperId: _xiDraft.wicketkeeperId,
            opponentPlayers: _opponentPlayers,
            opponentCaptain: _opponentCaptain,
            opponentWicketkeeper: _opponentWicketkeeper,
            matchNotes: notes,
            assignedScorerId: _assignedScorerId,
            assignedScorerUserId: assignedUserId,
            backupScorerId: _backupScorerId,
            backupScorerUserId: backupUserId,
          );

    if (ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isEditing ? 'Match updated.' : 'Match scheduled and saved.',
          ),
        ),
      );
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(matchControllerProvider);
    final roster = ref.watch(playersListProvider).value ?? const [];

    if (!_isEditing &&
        !_prefilledSuggested &&
        _xiDraft.playingXiIds.isEmpty &&
        roster.isNotEmpty) {
      _prefilledSuggested = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _xiDraft.playingXiIds.isEmpty) {
          setState(() {
            _xiDraft = PlayingXiDraft.suggestedFromRoster(roster);
          });
        }
      });
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit Match' : 'Schedule Match'),
      ),
      body: ResponsiveContent(
        maxWidth: 820,
        child: Column(
          children: [
            // Step Indicator
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.xs,
              ),
              child: SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('1. Details')),
                  ButtonSegment(value: 1, label: Text('2. Playing XI')),
                  ButtonSegment(value: 2, label: Text('3. Preview')),
                ],
                selected: {_step},
                onSelectionChanged: (sel) {
                  final target = sel.first;
                  if (_step == 0 &&
                      target > 0 &&
                      !(_formKey.currentState?.validate() ?? false)) {
                    return;
                  }
                  setState(() => _step = target);
                },
              ),
            ),
            if (state.hasError)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: EditorialNoticeBanner(
                  message: state.error.toString(),
                  icon: Icons.error_outline_rounded,
                  color: AppColors.error,
                ),
              ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: switch (_step) {
                  0 => _buildStepDetails(),
                  1 => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        PlayingXiEditor(
                          roster: roster,
                          draft: _xiDraft,
                          onChanged: (next) => setState(() => _xiDraft = next),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        _buildScorerAndOpponentSection(roster),
                      ],
                    ),
                  _ => _buildStepPreview(roster),
                },
              ),
            ),
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(color: Theme.of(context).dividerColor),
                  ),
                ),
                child: Row(
                  children: [
                    if (_step > 0) ...[
                      Expanded(
                        child: OutlinedButton(
                          onPressed: state.isLoading
                              ? null
                              : () => setState(() => _step -= 1),
                          child: const Text('Back'),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                    ],
                    if (_step < 2)
                      Expanded(
                        child: FilledButton(
                          onPressed: state.isLoading ? null : _nextStep,
                          child: const Text('Continue'),
                        ),
                      )
                    else
                      Expanded(
                        child: FilledButton(
                          onPressed: state.isLoading ? null : _submit,
                          child: state.isLoading
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  _isEditing ? 'Save Match' : 'Save Schedule',
                                ),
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

  Widget _buildStepDetails() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _titleCtrl,
            decoration: const InputDecoration(labelText: 'Match Title *'),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Required' : null,
          ),
          const SizedBox(height: AppSpacing.sm),
          TextFormField(
            controller: _opponentCtrl,
            decoration: const InputDecoration(labelText: 'Opponent Team *'),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Required' : null,
          ),
          const SizedBox(height: AppSpacing.sm),
          TextFormField(
            controller: _venueCtrl,
            decoration: const InputDecoration(labelText: 'Venue *'),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Required' : null,
          ),
          const SizedBox(height: AppSpacing.sm),
          EditorialSurfaceGroup(
            children: [
              ListTile(
                leading: const Icon(Icons.event, color: AppColors.goldPrimary),
                title: const Text('Match Date & Start Time'),
                subtitle: Text(
                  DateFormat('EEE, dd MMM yyyy • hh:mm a').format(_matchDate),
                ),
                trailing: const Icon(Icons.edit_calendar_outlined),
                onTap: _pickDateTime,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          DropdownButtonFormField<MatchFormat>(
            initialValue: _format,
            decoration: const InputDecoration(labelText: 'Match Format'),
            items: MatchFormat.values
                .map(
                  (f) => DropdownMenuItem(value: f, child: Text(f.label)),
                )
                .toList(),
            onChanged: (v) {
              if (v == null) return;
              setState(() {
                _format = v;
                if (v != MatchFormat.custom) {
                  _oversCtrl.text = v.defaultOvers.toString();
                }
              });
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          TextFormField(
            controller: _oversCtrl,
            enabled: _format == MatchFormat.custom,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Overs *'),
            validator: (v) {
              final n = int.tryParse(v?.trim() ?? '');
              if (n == null || n <= 0) return 'Enter valid overs';
              return null;
            },
          ),
          if (_isEditing) ...[
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<MatchStatus>(
              initialValue: _status,
              decoration: const InputDecoration(labelText: 'Status'),
              items: MatchStatus.values
                  .map(
                    (s) => DropdownMenuItem(value: s, child: Text(s.label)),
                  )
                  .toList(),
              onChanged: (v) => setState(() => _status = v ?? _status),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          TextFormField(
            controller: _notesCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Match Notes (Optional)',
              hintText: 'Kit color, reporting time, pitch info...',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScorerAndOpponentSection(List<PlayerProfile> roster) {
    final activePlayers = roster.where((p) => p.isActive).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const EditorialSectionHeader(
          title: 'Authorised Live Scorer',
          subtitle: 'Assign a squad member to operate live scoring (optional)',
        ),
        const SizedBox(height: AppSpacing.xs),
        DropdownButtonFormField<String?>(
          initialValue: _assignedScorerId,
          decoration: const InputDecoration(labelText: 'Primary Live Scorer'),
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('Super Admin Only (Unassigned)'),
            ),
            ...activePlayers.map(
              (p) => DropdownMenuItem<String?>(
                value: p.id,
                child: Text('#${p.formattedJerseyNumber} ${p.displayName}'),
              ),
            ),
          ],
          onChanged: (v) => setState(() => _assignedScorerId = v),
        ),
        const SizedBox(height: AppSpacing.sm),
        DropdownButtonFormField<String?>(
          initialValue: _backupScorerId,
          decoration: const InputDecoration(
            labelText: 'Backup Scorer (Optional)',
          ),
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('None'),
            ),
            ...activePlayers
                .where((p) => p.id != _assignedScorerId)
                .map(
                  (p) => DropdownMenuItem<String?>(
                    value: p.id,
                    child: Text('#${p.formattedJerseyNumber} ${p.displayName}'),
                  ),
                ),
          ],
          onChanged: (v) => setState(() => _backupScorerId = v),
        ),
        const SizedBox(height: AppSpacing.lg),
        const EditorialSectionHeader(
          title: 'Opponent Squad (Optional)',
          subtitle: 'Add opponent players if known — can be skipped or edited later',
        ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _oppPlayerCtrl,
                decoration: const InputDecoration(
                  labelText: 'Opponent Player Name',
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            FilledButton(
              onPressed: () {
                final name = _oppPlayerCtrl.text.trim();
                if (name.isEmpty || _opponentPlayers.contains(name)) return;
                setState(() {
                  _opponentPlayers.add(name);
                  _oppPlayerCtrl.clear();
                });
              },
              child: const Text('Add'),
            ),
          ],
        ),
        if (_opponentPlayers.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: _opponentPlayers.map((name) {
              return InputChip(
                label: Text(name),
                onDeleted: () {
                  setState(() {
                    _opponentPlayers.remove(name);
                    if (_opponentCaptain == name) _opponentCaptain = null;
                    if (_opponentWicketkeeper == name) {
                      _opponentWicketkeeper = null;
                    }
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: AppSpacing.sm),
          DropdownButtonFormField<String?>(
            initialValue: _opponentCaptain,
            decoration: const InputDecoration(
              labelText: 'Opponent Captain (Optional)',
            ),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('None')),
              ..._opponentPlayers.map(
                (n) => DropdownMenuItem<String?>(value: n, child: Text(n)),
              ),
            ],
            onChanged: (v) => setState(() => _opponentCaptain = v),
          ),
          const SizedBox(height: AppSpacing.sm),
          DropdownButtonFormField<String?>(
            initialValue: _opponentWicketkeeper,
            decoration: const InputDecoration(
              labelText: 'Opponent Wicketkeeper (Optional)',
            ),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('None')),
              ..._opponentPlayers.map(
                (n) => DropdownMenuItem<String?>(value: n, child: Text(n)),
              ),
            ],
            onChanged: (v) => setState(() => _opponentWicketkeeper = v),
          ),
        ],
      ],
    );
  }

  Widget _buildStepPreview(List<PlayerProfile> roster) {
    final byId = {for (final p in roster) p.id: p};
    final dateStr =
        DateFormat('EEE, dd MMM yyyy • hh:mm a').format(_matchDate);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const EditorialSectionHeader(title: 'Match Summary'),
        const SizedBox(height: AppSpacing.xs),
        EditorialSurfaceGroup(
          children: [
            ListTile(
              dense: true,
              title: const Text('Fixture'),
              trailing: Text(
                'BEYOND 11 vs ${_opponentCtrl.text.trim()}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            ListTile(
              dense: true,
              title: const Text('Title'),
              trailing: Text(_titleCtrl.text.trim()),
            ),
            ListTile(
              dense: true,
              title: const Text('Venue'),
              trailing: Text(_venueCtrl.text.trim()),
            ),
            ListTile(
              dense: true,
              title: const Text('Date & Time'),
              trailing: Text(dateStr),
            ),
            ListTile(
              dense: true,
              title: const Text('Format'),
              trailing: Text('${_format.label} (${_oversCtrl.text.trim()} Ov)'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if (!_xiDraft.isValidXi) ...[
          EditorialNoticeBanner(
            message:
                '${_xiDraft.validationMessage} You can still save the schedule and complete the XI later from Match Details.',
            icon: Icons.info_outline_rounded,
            color: AppColors.warning,
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        EditorialSectionHeader(
          title: 'Batting Order (${_xiDraft.playingXiIds.length}/11)',
        ),
        const SizedBox(height: AppSpacing.xs),
        if (_xiDraft.playingXiIds.isEmpty)
          const Text('No Playing XI selected yet.')
        else
          EditorialSurfaceGroup(
            children: [
              for (var i = 0; i < _xiDraft.playingXiIds.length; i++)
                Builder(
                  builder: (context) {
                    final id = _xiDraft.playingXiIds[i];
                    final p = byId[id];
                    final tags = <String>[
                      if (_xiDraft.captainId == id) 'C',
                      if (_xiDraft.wicketkeeperId == id) 'WK',
                    ];
                    return ListTile(
                      dense: true,
                      leading: Text(
                        '${i + 1}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppColors.goldPrimary,
                        ),
                      ),
                      title: Text(
                        p?.displayName ?? id,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        p != null
                            ? '#${p.formattedJerseyNumber} • ${p.primaryRole}'
                            : '',
                      ),
                      trailing: tags.isEmpty
                          ? null
                          : StatusBadge(
                              label: tags.join(' / '),
                              color: AppColors.goldPrimary,
                            ),
                    );
                  },
                ),
            ],
          ),
        if (_xiDraft.substituteIds.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          EditorialSectionHeader(
            title: 'Substitutes (${_xiDraft.substituteIds.length})',
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: _xiDraft.substituteIds.map((id) {
              final p = byId[id];
              return Chip(
                label: Text(
                  p != null
                      ? '${p.displayName} (#${p.formattedJerseyNumber})'
                      : id,
                ),
              );
            }).toList(),
          ),
        ],
      ],
    );
  }
}
