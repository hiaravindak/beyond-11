import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../matches/presentation/providers/match_providers.dart';
import '../../domain/announcement.dart';
import '../providers/announcement_providers.dart';

class CreateEditAnnouncementScreen extends ConsumerStatefulWidget {
  const CreateEditAnnouncementScreen({super.key, this.existing});

  final Announcement? existing;

  @override
  ConsumerState<CreateEditAnnouncementScreen> createState() =>
      _CreateEditAnnouncementScreenState();
}

class _CreateEditAnnouncementScreenState
    extends ConsumerState<CreateEditAnnouncementScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  late AnnouncementCategory _category;
  late DateTime _announcementDate;
  DateTime? _expiryDate;
  String? _matchId;
  bool _sendPush = true;
  Uint8List? _imageBytes;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _descCtrl = TextEditingController(text: e?.description ?? '');
    _category = e?.category ?? AnnouncementCategory.matchDay;
    _announcementDate = e?.announcementDate ?? DateTime.now();
    _expiryDate = e?.expiryDate;
    _matchId = e?.matchId;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1400,
      imageQuality: 85,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() => _imageBytes = bytes);
  }

  Future<void> _pickDateTime({required bool isExpiry}) async {
    final initial = isExpiry
        ? (_expiryDate ?? DateTime.now().add(const Duration(days: 7)))
        : _announcementDate;
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2025),
      lastDate: DateTime(2030),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    final combined = DateTime(
      date.year,
      date.month,
      date.day,
      time?.hour ?? initial.hour,
      time?.minute ?? initial.minute,
    );
    setState(() {
      if (isExpiry) {
        _expiryDate = combined;
      } else {
        _announcementDate = combined;
      }
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final user = ref.read(authStateProvider).value;
    if (user == null) return;

    final ctrl = ref.read(announcementControllerProvider.notifier);
    final ok = _isEditing
        ? await ctrl.updateAnnouncement(
            id: widget.existing!.id,
            title: _titleCtrl.text,
            description: _descCtrl.text,
            category: _category,
            announcementDate: _announcementDate,
            expiryDate: _expiryDate,
            newImageBytes: _imageBytes,
            matchId: _matchId,
          )
        : await ctrl.create(
            title: _titleCtrl.text,
            description: _descCtrl.text,
            category: _category,
            announcementDate: _announcementDate,
            publishedBy: user.uid,
            publishedByName: user.displayName,
            expiryDate: _expiryDate,
            imageBytes: _imageBytes,
            matchId: _matchId,
            sendPushNotification: _sendPush,
          );

    if (ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isEditing
                ? 'Announcement updated.'
                : 'Announcement published.',
          ),
        ),
      );
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(announcementControllerProvider);
    final matches = ref.watch(matchesListProvider).value ?? const [];

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit Announcement' : 'Post Announcement'),
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.md),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (state.hasError) ...[
                Text(
                  state.error.toString(),
                  style: const TextStyle(color: AppColors.error),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              DropdownButtonFormField<AnnouncementCategory>(
                initialValue: _category,
                decoration: const InputDecoration(labelText: 'Category'),
                items: AnnouncementCategory.values
                    .map(
                      (c) => DropdownMenuItem(value: c, child: Text(c.label)),
                    )
                    .toList(),
                onChanged: (v) => setState(() => _category = v ?? _category),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: _titleCtrl,
                decoration: const InputDecoration(labelText: 'Title *'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Title is required' : null,
              ),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: _descCtrl,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'Description *'),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Description is required'
                    : null,
              ),
              const SizedBox(height: AppSpacing.sm),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event),
                title: const Text('Announcement Date & Time'),
                subtitle: Text(
                  DateFormat('dd MMM yyyy, hh:mm a').format(_announcementDate),
                ),
                trailing: const Icon(Icons.edit_calendar_outlined),
                onTap: () => _pickDateTime(isExpiry: false),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.timer_off_outlined),
                title: const Text('Expiry Date (Optional)'),
                subtitle: Text(
                  _expiryDate == null
                      ? 'No expiry'
                      : DateFormat('dd MMM yyyy, hh:mm a').format(_expiryDate!),
                ),
                trailing: _expiryDate != null
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () => setState(() => _expiryDate = null),
                      )
                    : const Icon(Icons.edit_calendar_outlined),
                onTap: () => _pickDateTime(isExpiry: true),
              ),
              if (matches.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                DropdownButtonFormField<String?>(
                  initialValue: _matchId,
                  decoration: const InputDecoration(
                    labelText: 'Link to Match (Optional)',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('None'),
                    ),
                    ...matches.map(
                      (m) => DropdownMenuItem<String?>(
                        value: m.id,
                        child: Text('vs ${m.opponent} (${m.overs} Ov)'),
                      ),
                    ),
                  ],
                  onChanged: (v) => setState(() => _matchId = v),
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              OutlinedButton.icon(
                onPressed: state.isLoading ? null : _pickImage,
                icon: const Icon(Icons.image_outlined),
                label: Text(
                  _imageBytes != null
                      ? 'Image Selected (Tap to Change)'
                      : 'Attach Image (Optional)',
                ),
              ),
              if (!_isEditing) ...[
                const SizedBox(height: AppSpacing.xs),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Send Push Notification to Team'),
                  subtitle: const Text(
                    'Notifies all BEYOND 11 players via Firebase Cloud Messaging',
                  ),
                  value: _sendPush,
                  onChanged: (v) => setState(() => _sendPush = v),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                onPressed: state.isLoading ? null : _submit,
                child: Text(
                  _isEditing ? 'Save Changes' : 'Publish Announcement',
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }
}
