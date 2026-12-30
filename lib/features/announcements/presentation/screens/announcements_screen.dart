import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/mock/mock_repositories.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/beyond_illustrations.dart';
import '../../../../core/widgets/editorial_components.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../domain/announcement.dart';
import '../providers/announcement_providers.dart';
import '../widgets/announcement_card.dart';
import 'create_edit_announcement_screen.dart';

class AnnouncementsScreen extends ConsumerStatefulWidget {
  const AnnouncementsScreen({super.key});

  @override
  ConsumerState<AnnouncementsScreen> createState() =>
      _AnnouncementsScreenState();
}

class _AnnouncementsScreenState extends ConsumerState<AnnouncementsScreen> {
  bool _showExpiredHistory = false;

  @override
  Widget build(BuildContext context, ) {
    final user = ref.watch(authStateProvider).value;
    final isAdmin = user?.role.isSuperAdmin ?? false;
    final allAsync = ref.watch(announcementsListProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Team Announcements'),
        actions: [
          TextButton.icon(
            onPressed: () =>
                setState(() => _showExpiredHistory = !_showExpiredHistory),
            icon: Icon(
              _showExpiredHistory ? Icons.filter_list_off : Icons.history,
              color: Colors.white,
            ),
            label: Text(
              _showExpiredHistory ? 'Active' : 'History',
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const CreateEditAnnouncementScreen(),
                  ),
                );
              },
              icon: const Icon(Icons.campaign_outlined),
              label: const Text('Post'),
            )
          : null,
      body: ResponsiveContent(
        maxWidth: 820,
        child: allAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => ErrorStateView(message: 'Error: $err'),
          data: (all) {
            final now = DateTime.now();
            final items = _showExpiredHistory
                ? all
                : all.where((a) => a.isActiveAt(now)).toList();

            if (items.isEmpty) {
              return const EmptyStateView(
                icon: Icons.campaign_outlined,
                illustration: BeyondIllustrationType.updates,
                title: 'No Announcements',
                message: 'Team updates and matchday notices will appear here.',
              );
            }

            return ListView.separated(
            padding: const EdgeInsets.all(AppSpacing.md),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
            itemBuilder: (context, index) {
              final item = items[index];
              return AnnouncementCard(
                announcement: item,
                isAdmin: isAdmin,
                onTap: () {
                  ref
                      .read(readAnnouncementIdsProvider.notifier)
                      .markRead(item.id);
                  if (ref.read(isMockModeProvider)) {
                    ref.read(mockClubStoreProvider).markAnnouncementRead(item.id);
                  }
                  showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    builder: (ctx) => _AnnouncementDetailSheet(announcement: item),
                  );
                },
                onEdit: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          CreateEditAnnouncementScreen(existing: item),
                    ),
                  );
                },
                onDelete: () async {
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Delete Announcement?'),
                      content: Text('Delete "${item.title}" permanently?'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(ctx).pop(false),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.of(ctx).pop(true),
                          child: const Text('Delete'),
                        ),
                      ],
                    ),
                  );
                  if (confirm == true) {
                    await ref
                        .read(announcementControllerProvider.notifier)
                        .delete(item.id);
                  }
                },
              );
            },
          );
        },
        ),
      ),
    );
  }
}

class _AnnouncementDetailSheet extends StatelessWidget {
  const _AnnouncementDetailSheet({required this.announcement});

  final Announcement announcement;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              announcement.category.label.toUpperCase(),
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: 1.0,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              announcement.title,
              style: theme.textTheme.headlineMedium,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Posted by ${announcement.publishedByName}',
              style: theme.textTheme.bodySmall,
            ),
            const Divider(height: AppSpacing.lg),
            Text(
              announcement.description,
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: AppSpacing.lg),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Close'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
