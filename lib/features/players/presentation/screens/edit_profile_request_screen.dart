import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/player_profile.dart';
import '../providers/player_providers.dart';
import '../widgets/player_avatar.dart';

class EditProfileRequestScreen extends ConsumerStatefulWidget {
  const EditProfileRequestScreen({
    super.key,
    required this.player,
    required this.contact,
  });

  final PlayerProfile player;
  final PrivatePlayerContact contact;

  @override
  ConsumerState<EditProfileRequestScreen> createState() =>
      _EditProfileRequestScreenState();
}

class _EditProfileRequestScreenState
    extends ConsumerState<EditProfileRequestScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _fullNameCtrl;
  late final TextEditingController _jerseyNameCtrl;
  late final TextEditingController _jerseyNumberCtrl;
  late final TextEditingController _dobCtrl;
  late final TextEditingController _battingStyleCtrl;
  late final TextEditingController _bowlingStyleCtrl;
  late final TextEditingController _primaryRoleCtrl;
  late final TextEditingController _battingPosCtrl;
  late final TextEditingController _inspirationCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _emergencyCtrl;

  Uint8List? _stagedPhotoBytes;
  String? _stagedPhotoExt;

  @override
  void initState() {
    super.initState();
    final p = widget.player;
    final c = widget.contact;
    _fullNameCtrl = TextEditingController(text: p.fullName);
    _jerseyNameCtrl = TextEditingController(text: p.jerseyName);
    _jerseyNumberCtrl = TextEditingController(text: p.jerseyNumber.toString());
    _dobCtrl = TextEditingController(text: p.dateOfBirth ?? '');
    _battingStyleCtrl = TextEditingController(text: p.battingStyle);
    _bowlingStyleCtrl = TextEditingController(text: p.bowlingStyle);
    _primaryRoleCtrl = TextEditingController(text: p.primaryRole);
    _battingPosCtrl = TextEditingController(text: p.battingPosition);
    _inspirationCtrl = TextEditingController(text: p.inspiration ?? '');
    _phoneCtrl = TextEditingController(text: c.phone ?? '');
    _emergencyCtrl = TextEditingController(text: c.emergencyContact ?? '');
  }

  @override
  void dispose() {
    _fullNameCtrl.dispose();
    _jerseyNameCtrl.dispose();
    _jerseyNumberCtrl.dispose();
    _dobCtrl.dispose();
    _battingStyleCtrl.dispose();
    _bowlingStyleCtrl.dispose();
    _primaryRoleCtrl.dispose();
    _battingPosCtrl.dispose();
    _inspirationCtrl.dispose();
    _phoneCtrl.dispose();
    _emergencyCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      imageQuality: 85,
    );
    if (file == null || !mounted) return;
    final ext = file.name.split('.').last.toLowerCase();
    const allowed = {'jpg', 'jpeg', 'png', 'webp'};
    if (!allowed.contains(ext)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a JPG, PNG, or WebP image.'),
        ),
      );
      return;
    }
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    if (bytes.lengthInBytes > 5 * 1024 * 1024) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Photo must be 5 MB or smaller.'),
        ),
      );
      return;
    }
    setState(() {
      _stagedPhotoBytes = bytes;
      _stagedPhotoExt = ext == 'png' ? 'png' : 'jpeg';
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final proposed = <String, dynamic>{
      'fullName': _fullNameCtrl.text.trim(),
      'jerseyName': _jerseyNameCtrl.text.trim(),
      'jerseyNumber': int.parse(_jerseyNumberCtrl.text.trim()),
      'dateOfBirth': _dobCtrl.text.trim().isEmpty ? null : _dobCtrl.text.trim(),
      'battingStyle': _battingStyleCtrl.text.trim(),
      'bowlingStyle': _bowlingStyleCtrl.text.trim(),
      'primaryRole': _primaryRoleCtrl.text.trim(),
      'battingPosition': _battingPosCtrl.text.trim(),
      'inspiration': _inspirationCtrl.text.trim().isEmpty
          ? null
          : _inspirationCtrl.text.trim(),
      'phone': _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
      'emergencyContact': _emergencyCtrl.text.trim().isEmpty
          ? null
          : _emergencyCtrl.text.trim(),
    };

    final ok = await ref
        .read(playerActionControllerProvider.notifier)
        .submitEditRequest(
          currentProfile: widget.player,
          currentContact: widget.contact,
          proposedChanges: proposed,
          stagedPhotoBytes: _stagedPhotoBytes,
          stagedPhotoExtension: _stagedPhotoExt,
        );

    if (ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Profile edit request submitted to Super Admin AK for approval.',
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

    return Scaffold(
      appBar: AppBar(title: const Text('Request Profile Edit')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: AppColors.goldPrimary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                ),
                child: const Text(
                  'Your changes will be reviewed by Super Admin AK (#33). '
                  'Official profile data updates only after approval.',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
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
              Center(
                child: Column(
                  children: [
                    if (_stagedPhotoBytes != null)
                      CircleAvatar(
                        radius: 44,
                        backgroundImage: MemoryImage(_stagedPhotoBytes!),
                      )
                    else
                      PlayerAvatar(
                        name: widget.player.fullName,
                        photoUrl: widget.player.photoUrl,
                        size: 88,
                      ),
                    const SizedBox(height: AppSpacing.xs),
                    TextButton.icon(
                      onPressed: isLoading ? null : _pickPhoto,
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Propose New Photo'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _fullNameCtrl,
                decoration: const InputDecoration(labelText: 'Full Name'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: _jerseyNameCtrl,
                decoration: const InputDecoration(labelText: 'Jersey Name'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: _jerseyNumberCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Jersey Number'),
                validator: (v) =>
                    int.tryParse(v?.trim() ?? '') == null ? 'Enter a number' : null,
              ),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: _primaryRoleCtrl,
                decoration: const InputDecoration(labelText: 'Primary Role'),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: _battingStyleCtrl,
                decoration: const InputDecoration(labelText: 'Batting Style'),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: _bowlingStyleCtrl,
                decoration: const InputDecoration(labelText: 'Bowling Style'),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: _battingPosCtrl,
                decoration:
                    const InputDecoration(labelText: 'Batting Position'),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: _dobCtrl,
                decoration: const InputDecoration(
                  labelText: 'Date of Birth (Optional)',
                  hintText: 'YYYY-MM-DD',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: _inspirationCtrl,
                decoration: const InputDecoration(
                  labelText: 'Cricket Inspiration (Optional)',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone Number (Private)',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: _emergencyCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Emergency Contact (Private)',
                ),
              ),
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
                    : const Text('Submit Changes for Approval'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
