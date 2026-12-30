import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../auth/presentation/screens/login_screen.dart';
import '../../../players/domain/player_profile.dart';
import '../../../players/presentation/providers/player_providers.dart';

class AddPlayerScreen extends ConsumerStatefulWidget {
  const AddPlayerScreen({
    super.key,
    this.existingPlayer,
    this.existingContact,
  });

  final PlayerProfile? existingPlayer;
  final PrivatePlayerContact? existingContact;

  @override
  ConsumerState<AddPlayerScreen> createState() => _AddPlayerScreenState();
}

class _AddPlayerScreenState extends ConsumerState<AddPlayerScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailCtrl;
  late final TextEditingController _fullNameCtrl;
  late final TextEditingController _jerseyNameCtrl;
  late final TextEditingController _jerseyNumberCtrl;
  late final TextEditingController _dobCtrl;
  late final TextEditingController _inspirationCtrl;
  late final TextEditingController _phoneCtrl;

  late String _primaryRole;
  late String _battingStyle;
  late String _bowlingStyle;
  late String _battingPosition;
  late bool _isActive;

  bool get _isEditing => widget.existingPlayer != null;

  @override
  void initState() {
    super.initState();
    final p = widget.existingPlayer;
    final c = widget.existingContact;
    _emailCtrl = TextEditingController(
      text: c?.email ?? p?.authorizedEmail ?? '',
    );
    _fullNameCtrl = TextEditingController(text: p?.fullName ?? '');
    _jerseyNameCtrl = TextEditingController(text: p?.jerseyName ?? '');
    _jerseyNumberCtrl = TextEditingController(
      text: p != null ? p.formattedJerseyNumber : '',
    );
    _dobCtrl = TextEditingController(text: p?.dateOfBirth ?? '');
    _inspirationCtrl = TextEditingController(text: p?.inspiration ?? '');
    _phoneCtrl = TextEditingController(text: c?.phone ?? '');

    _primaryRole = p?.primaryRole ?? PlayerProfileOptions.primaryRoles[2];
    _battingStyle = p?.battingStyle ?? PlayerProfileOptions.battingStyles.first;
    _bowlingStyle = p?.bowlingStyle ?? 'Right-arm Medium';
    _battingPosition = p?.battingPosition ?? 'No. 4';
    _isActive = p?.isActive ?? true;
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _fullNameCtrl.dispose();
    _jerseyNameCtrl.dispose();
    _jerseyNumberCtrl.dispose();
    _dobCtrl.dispose();
    _inspirationCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final jerseyNum = int.parse(_jerseyNumberCtrl.text.trim());
    final cleanJerseyName = _jerseyNameCtrl.text.trim().isEmpty
        ? _fullNameCtrl.text.trim().toUpperCase()
        : _jerseyNameCtrl.text.trim().toUpperCase();

    bool ok;
    if (_isEditing) {
      final existing = widget.existingPlayer!;
      ok = await ref
          .read(playerActionControllerProvider.notifier)
          .updatePlayerDirect(
            playerId: existing.id,
            publicFields: {
              'authorized_email': _emailCtrl.text.trim().isEmpty
                  ? null
                  : _emailCtrl.text.trim().toLowerCase(),
              'full_name': _fullNameCtrl.text.trim(),
              'jersey_name': cleanJerseyName,
              'jersey_number': jerseyNum,
              'primary_role': _primaryRole,
              'batting_style': _battingStyle,
              'bowling_style': _bowlingStyle,
              'batting_position': _battingPosition,
              'date_of_birth':
                  _dobCtrl.text.trim().isEmpty ? null : _dobCtrl.text.trim(),
              'inspiration': _inspirationCtrl.text.trim().isEmpty
                  ? null
                  : _inspirationCtrl.text.trim(),
              'is_active': _isActive,
            },
            privateContactFields: {
              'email': _emailCtrl.text.trim().isEmpty
                  ? null
                  : _emailCtrl.text.trim().toLowerCase(),
              'phone': _phoneCtrl.text.trim().isEmpty
                  ? null
                  : _phoneCtrl.text.trim(),
            },
          );
    } else {
      ok = await ref.read(playerActionControllerProvider.notifier).createPlayer(
            email: _emailCtrl.text,
            fullName: _fullNameCtrl.text,
            jerseyName: cleanJerseyName,
            jerseyNumber: jerseyNum,
            primaryRole: _primaryRole,
            battingStyle: _battingStyle,
            bowlingStyle: _bowlingStyle,
            battingPosition: _battingPosition,
            dateOfBirth:
                _dobCtrl.text.trim().isEmpty ? null : _dobCtrl.text.trim(),
            inspiration: _inspirationCtrl.text.trim().isEmpty
                ? null
                : _inspirationCtrl.text.trim(),
            phone:
                _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
          );
    }

    if (ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isEditing
                ? 'Player record updated.'
                : 'Player registered (#${jerseyNum.toString().padLeft(2, '0')}).',
          ),
        ),
      );
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final actionState = ref.watch(playerActionControllerProvider);
    final isLoading = actionState.isLoading;
    final players = ref.watch(playersListProvider).value ?? const [];

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit BEYOND 11 Player' : 'Add BEYOND 11 Player'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (actionState.hasError) ...[
                Text(
                  actionState.error.toString(),
                  style: const TextStyle(
                    color: AppColors.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              TextFormField(
                controller: _fullNameCtrl,
                decoration: InputDecoration(
                  labelText: 'Actual Full Name *',
                  helperText: _isEditing && _fullNameCtrl.text.trim().isEmpty
                      ? 'Full name is currently pending completion.'
                      : null,
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Full name is required' : null,
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _jerseyNameCtrl,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(
                        labelText: 'Jersey Name *',
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Required'
                          : null,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: TextFormField(
                      controller: _jerseyNumberCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Jersey # *',
                        hintText: '01',
                      ),
                      validator: (v) {
                        final numVal = int.tryParse(v?.trim() ?? '');
                        if (numVal == null || numVal < 0 || numVal > 999) {
                          return 'Invalid #';
                        }
                        final dup = players.any(
                          (p) =>
                              p.id != widget.existingPlayer?.id &&
                              p.jerseyNumber == numVal,
                        );
                        if (dup) return 'Duplicate #';
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: 'Mobile Number (Private)',
                  helperText: _isEditing && _phoneCtrl.text.trim().isEmpty
                      ? 'Mobile number is currently pending.'
                      : null,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email Address (Optional)',
                  helperText: 'Used for Google Sign-In linking when enabled.',
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return null;
                  final formatErr = AuthValidators.validateEmail(v);
                  if (formatErr != null) return formatErr;
                  final normalized = v.trim().toLowerCase();
                  final dupEmail = players.any(
                    (p) =>
                        p.id != widget.existingPlayer?.id &&
                        p.authorizedEmail?.trim().toLowerCase() == normalized,
                  );
                  if (dupEmail) {
                    return 'This email is already authorized for another player.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.sm),
              DropdownButtonFormField<String>(
                initialValue: _primaryRole,
                decoration: const InputDecoration(labelText: 'Primary Role'),
                items: PlayerProfileOptions.withCurrent(
                  PlayerProfileOptions.primaryRoles,
                  _primaryRole,
                )
                    .map(
                      (r) => DropdownMenuItem(value: r, child: Text(r)),
                    )
                    .toList(),
                onChanged: (v) =>
                    setState(() => _primaryRole = v ?? _primaryRole),
              ),
              const SizedBox(height: AppSpacing.sm),
              DropdownButtonFormField<String>(
                initialValue: _battingStyle,
                decoration: const InputDecoration(labelText: 'Batting Style'),
                items: PlayerProfileOptions.withCurrent(
                  PlayerProfileOptions.battingStyles,
                  _battingStyle,
                )
                    .map(
                      (s) => DropdownMenuItem(value: s, child: Text(s)),
                    )
                    .toList(),
                onChanged: (v) =>
                    setState(() => _battingStyle = v ?? _battingStyle),
              ),
              const SizedBox(height: AppSpacing.sm),
              DropdownButtonFormField<String>(
                initialValue: _bowlingStyle,
                decoration: const InputDecoration(labelText: 'Bowling Style'),
                items: PlayerProfileOptions.withCurrent(
                  PlayerProfileOptions.bowlingStyles,
                  _bowlingStyle,
                )
                    .map(
                      (s) => DropdownMenuItem(value: s, child: Text(s)),
                    )
                    .toList(),
                onChanged: (v) =>
                    setState(() => _bowlingStyle = v ?? _bowlingStyle),
              ),
              const SizedBox(height: AppSpacing.sm),
              DropdownButtonFormField<String>(
                initialValue: _battingPosition,
                decoration:
                    const InputDecoration(labelText: 'Batting Position'),
                items: PlayerProfileOptions.withCurrent(
                  PlayerProfileOptions.battingPositions,
                  _battingPosition,
                )
                    .map(
                      (p) => DropdownMenuItem(value: p, child: Text(p)),
                    )
                    .toList(),
                onChanged: (v) =>
                    setState(() => _battingPosition = v ?? _battingPosition),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: _dobCtrl,
                decoration: InputDecoration(
                  labelText: 'Date of Birth (Optional)',
                  hintText: 'YYYY-MM-DD',
                  suffixIcon: IconButton(
                    tooltip: 'Pick Date',
                    icon: const Icon(Icons.calendar_today_outlined),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate:
                            DateTime.tryParse(_dobCtrl.text.trim()) ??
                                DateTime(2000, 1, 1),
                        firstDate: DateTime(1950),
                        lastDate: DateTime.now(),
                      );
                      if (picked != null) {
                        _dobCtrl.text =
                            '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
                      }
                    },
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: _inspirationCtrl,
                decoration: const InputDecoration(
                  labelText: 'Cricket Inspiration (Optional)',
                ),
              ),
              if (_isEditing) ...[
                const SizedBox(height: AppSpacing.md),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Player Status (Active)'),
                  subtitle: const Text(
                    'Inactive players cannot sign in to BEYOND 11.',
                  ),
                  value: _isActive,
                  onChanged: (v) => setState(() => _isActive = v),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                onPressed: isLoading ? null : _submit,
                child: isLoading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        _isEditing
                            ? 'Save Player Changes'
                            : 'Create Player Account',
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
