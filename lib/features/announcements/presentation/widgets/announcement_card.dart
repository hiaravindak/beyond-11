import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/storage/signed_network_image.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/announcement.dart';

class AnnouncementCard extends StatelessWidget {
  const AnnouncementCard({
    super.key,
    required this.announcement,
    this.isAdmin = false,
    this.onEdit,
    this.onDelete,
    this.onTap,
  });

  final Announcement announcement;
  final bool isAdmin;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final VoidCallback? onTap;

  Color _categoryColor(AnnouncementCategory category) {
    return switch (category) {
      AnnouncementCategory.matchDay => AppColors.goldPrimary,
      AnnouncementCategory.importantUpdate => AppColors.error,
      AnnouncementCategory.tournament => AppColors.info,
      AnnouncementCategory.practice => AppColors.success,
      AnnouncementCategory.meeting => AppColors.warning,
      AnnouncementCategory.general => AppColors.navySurface,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final catColor = _categoryColor(announcement.category);
    final eventDateStr =
        DateFormat('dd MMM yyyy, hh:mm a').format(announcement.announcementDate);
    final publishedStr = announcement.publishedAt != null
        ? DateFormat('dd MMM').format(announcement.publishedAt!)
        : 'Just now';

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (announcement.imageUrl != null &&
                announcement.imageUrl!.isNotEmpty)
              AspectRatio(
                aspectRatio: 16 / 9,
                child: SignedNetworkImage(
                  imageRef: announcement.imageUrl!,
                  fit: BoxFit.cover,
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: catColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          announcement.category.label.toUpperCase(),
                          style: TextStyle(
                            color: catColor,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        'Posted $publishedStr',
                        style: theme.textTheme.labelSmall,
                      ),
                      if (isAdmin)
                        PopupMenuButton<String>(
                          onSelected: (value) {
                            if (value == 'edit') onEdit?.call();
                            if (value == 'delete') onDelete?.call();
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'edit', child: Text('Edit')),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text('Delete'),
                            ),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    announcement.title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    announcement.description,
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      const Icon(
                        Icons.event_note_outlined,
                        size: 14,
                        color: AppColors.goldPrimary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        eventDateStr,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (announcement.expiryDate != null) ...[
                        const Spacer(),
                        Text(
                          'Expires ${DateFormat('dd MMM').format(announcement.expiryDate!)}',
                          style: theme.textTheme.labelSmall,
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
