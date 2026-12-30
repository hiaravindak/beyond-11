import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/editorial_components.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/storage_usage_repository.dart';

class StorageUsageScreen extends ConsumerWidget {
  const StorageUsageScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAdmin = ref.watch(isSuperAdminProvider);
    final theme = Theme.of(context);

    if (!isAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Cloud Storage')),
        body: const ErrorStateView(
          message:
              'Access denied. Only Super Admin AK (#33) can view cloud storage usage.',
        ),
      );
    }

    final usageAsync = ref.watch(cloudStorageUsageProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cloud Storage Usage'),
        actions: [
          IconButton(
            tooltip: 'Refresh storage usage',
            onPressed: () => ref.invalidate(cloudStorageUsageProvider),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: ResponsiveContent(
        maxWidth: 820,
        child: usageAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => ErrorStateView(
            message: err.toString(),
            onRetry: () => ref.invalidate(cloudStorageUsageProvider),
          ),
          data: (report) {
            final updatedStr =
                DateFormat('dd MMM yyyy, hh:mm:ss a').format(report.fetchedAt);
            final pct = report.usagePercentage;

            return ListView(
              padding: const EdgeInsets.all(AppSpacing.md),
              children: [
                // Summary Banner
                Container(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  decoration: BoxDecoration(
                    color: AppColors.navyPrimary,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                    border: Border.all(
                      color: AppColors.goldPrimary.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const StatusBadge(
                        label: 'Supabase Storage',
                        color: AppColors.goldBright,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            formatStorageBytes(report.totalBytes),
                            style: theme.textTheme.displayMedium?.copyWith(
                              color: Colors.white,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Text(
                            '${report.totalFiles} file(s)',
                            style: const TextStyle(color: Colors.white70),
                          ),
                        ],
                      ),
                      if (pct != null && report.quotaBytes != null) ...[
                        const SizedBox(height: AppSpacing.sm),
                        LinearProgressIndicator(
                          value: (pct / 100).clamp(0.0, 1.0),
                          backgroundColor: Colors.white12,
                          color: AppColors.goldPrimary,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${pct.toStringAsFixed(1)}% of ${formatStorageBytes(report.quotaBytes!)} quota',
                          style: const TextStyle(
                            color: AppColors.goldBright,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'Last updated: $updatedStr',
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),

                if (report.quotaNote != null) ...[
                  EditorialNoticeBanner(
                    message: report.quotaNote!,
                    icon: Icons.info_outline_rounded,
                    color: AppColors.info,
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],

                const EditorialSectionHeader(
                  title: 'Usage by Bucket',
                  subtitle: 'Official BEYOND 11 Supabase storage buckets',
                ),
                const SizedBox(height: AppSpacing.xs),
                EditorialSurfaceGroup(
                  children: report.buckets.map((b) {
                    return ListTile(
                      leading: const Icon(
                        Icons.folder_outlined,
                        color: AppColors.goldPrimary,
                      ),
                      title: Text(
                        b.bucketId,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text('${b.fileCount} object(s)'),
                      trailing: Text(
                        formatStorageBytes(b.totalBytes),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
