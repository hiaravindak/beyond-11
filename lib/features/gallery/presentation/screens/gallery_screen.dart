import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/storage/signed_network_image.dart';
import '../../../../core/storage/storage_url_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../domain/gallery_item.dart';
import '../providers/gallery_providers.dart';

class GalleryScreen extends ConsumerStatefulWidget {
  const GalleryScreen({super.key});

  @override
  ConsumerState<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends ConsumerState<GalleryScreen> {
  GalleryMediaType? _filter;

  Future<void> _showUploadDialog() async {
    final titleCtrl = TextEditingController();
    final captionCtrl = TextEditingController();
    GalleryMediaType mediaType = GalleryMediaType.photo;
    XFile? pickedFile;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Upload to Team Gallery'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<GalleryMediaType>(
                  initialValue: mediaType,
                  decoration: const InputDecoration(labelText: 'Media Type'),
                  items: GalleryMediaType.values
                      .map(
                        (t) => DropdownMenuItem(value: t, child: Text(t.label)),
                      )
                      .toList(),
                  onChanged: (v) => setDialogState(() {
                    mediaType = v ?? GalleryMediaType.photo;
                    pickedFile = null;
                  }),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Title *'),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: captionCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Caption (optional)',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picker = ImagePicker();
                    final file = mediaType == GalleryMediaType.highlight
                        ? await picker.pickVideo(source: ImageSource.gallery)
                        : await picker.pickImage(
                            source: ImageSource.gallery,
                            imageQuality: 85,
                          );
                    if (file != null) {
                      setDialogState(() => pickedFile = file);
                    }
                  },
                  icon: Icon(
                    mediaType == GalleryMediaType.highlight
                        ? Icons.video_library_outlined
                        : Icons.photo_library_outlined,
                  ),
                  label: Text(
                    pickedFile == null
                        ? (mediaType == GalleryMediaType.highlight
                            ? 'Select Highlight Video'
                            : 'Select Photo')
                        : pickedFile!.name,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (titleCtrl.text.trim().isEmpty || pickedFile == null) {
                  return;
                }
                Navigator.of(ctx).pop(true);
              },
              child: const Text('Upload'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true && pickedFile != null) {
      final bytes = await pickedFile!.readAsBytes();
      final nameParts = pickedFile!.name.split('.');
      final ext = nameParts.length > 1 ? nameParts.last : 'jpg';
      final ok =
          await ref.read(galleryControllerProvider.notifier).uploadMedia(
                title: titleCtrl.text,
                caption: captionCtrl.text,
                mediaType: mediaType,
                bytes: bytes,
                fileExtension: ext,
              );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ok
                  ? 'Media uploaded to BEYOND 11 Gallery.'
                  : 'Upload failed. Check file size and permissions.',
            ),
          ),
        );
      }
    }

    titleCtrl.dispose();
    captionCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = ref.watch(isSuperAdminProvider);
    final itemsAsync = ref.watch(galleryItemsProvider);
    final uploadState = ref.watch(galleryControllerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Gallery & Highlights')),
      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
              onPressed: uploadState.isLoading ? null : _showUploadDialog,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: const Text('Upload'),
            )
          : null,
      body: SafeArea(
        top: false,
        child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
              0,
            ),
            child: Row(
              children: [
                FilterChip(
                  label: const Text('All'),
                  selected: _filter == null,
                  onSelected: (_) => setState(() => _filter = null),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('Photos'),
                  selected: _filter == GalleryMediaType.photo,
                  onSelected: (_) =>
                      setState(() => _filter = GalleryMediaType.photo),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('Highlights'),
                  selected: _filter == GalleryMediaType.highlight,
                  onSelected: (_) =>
                      setState(() => _filter = GalleryMediaType.highlight),
                ),
              ],
            ),
          ),
          if (uploadState.isLoading) const LinearProgressIndicator(),
          Expanded(
            child: itemsAsync.when(
              data: (items) {
                final filter = _filter;
                final filtered = filter == null
                    ? items
                    : items.where((i) => i.mediaType == filter).toList();

                if (filtered.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(AppSpacing.lg),
                      child: Text(
                        'No photos or match highlights uploaded yet.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.md),
                  itemBuilder: (context, index) {
                    final item = filtered[index];
                    return _GalleryItemCard(
                      item: item,
                      isAdmin: isAdmin,
                      onDelete: () async {
                        await ref
                            .read(galleryControllerProvider.notifier)
                            .deleteItem(item);
                      },
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Text('Unable to load gallery: $err'),
                ),
              ),
            ),
          ),
        ],
        ),
      ),
    );
  }
}

class _GalleryItemCard extends ConsumerWidget {
  const _GalleryItemCard({
    required this.item,
    required this.isAdmin,
    required this.onDelete,
  });

  final GalleryItem item;
  final bool isAdmin;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final dateStr = item.createdAt != null
        ? DateFormat('dd MMM yyyy').format(item.createdAt!)
        : '';

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: item.mediaType == GalleryMediaType.highlight
                ? Container(
                    color: AppColors.navyPrimary,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.play_circle_outline_rounded,
                            color: AppColors.goldBright,
                            size: 56,
                          ),
                          const SizedBox(height: 8),
                          FilledButton.tonal(
                            onPressed: () async {
                              final url = await ref
                                  .read(storageUrlServiceProvider)
                                  .resolveSignedUrl(item.mediaUrl);
                              if (url != null) {
                                await SharePlus.instance.share(
                                  ShareParams(
                                    text: '${item.title}\n$url',
                                  ),
                                );
                              }
                            },
                            child: const Text('Share / Open Highlight Link'),
                          ),
                        ],
                      ),
                    ),
                  )
                : SignedNetworkImage(
                    imageRef: item.mediaUrl,
                    fit: BoxFit.cover,
                    placeholder: const Center(
                      child: CircularProgressIndicator(),
                    ),
                    errorWidget: const Center(
                      child: Icon(Icons.broken_image_outlined, size: 40),
                    ),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: theme.textTheme.titleMedium,
                      ),
                      if (item.caption != null && item.caption!.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            item.caption!,
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                      if (dateStr.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            '${item.mediaType.label} • $dateStr',
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                    ],
                  ),
                ),
                if (isAdmin)
                  IconButton(
                    tooltip: 'Delete item',
                    onPressed: onDelete,
                    icon: const Icon(
                      Icons.delete_outline,
                      color: AppColors.error,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
