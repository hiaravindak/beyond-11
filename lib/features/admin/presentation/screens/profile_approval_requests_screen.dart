import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/storage/signed_network_image.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../players/domain/audit_log_entry.dart';
import '../../../players/domain/profile_edit_request.dart';
import '../../../players/presentation/providers/player_providers.dart';
import '../../../players/presentation/widgets/player_avatar.dart';

class ProfileApprovalRequestsScreen extends ConsumerWidget {
  const ProfileApprovalRequestsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requestsAsync = ref.watch(allEditRequestsProvider);
    final auditAsync = ref.watch(auditLogsProvider);

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('PROFILE APPROVAL REQUESTS'),
          bottom: const TabBar(
            labelColor: AppColors.goldBright,
            unselectedLabelColor: Colors.white70,
            indicatorColor: AppColors.goldPrimary,
            tabs: [
              Tab(text: 'Pending'),
              Tab(text: 'Reviewed'),
              Tab(text: 'Audit History'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            requestsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Error: $err')),
              data: (all) {
                final pending = all
                    .where((r) => r.status == EditRequestStatus.pending)
                    .toList();
                return _RequestsList(requests: pending, showActions: true);
              },
            ),
            requestsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Error: $err')),
              data: (all) {
                final reviewed = all
                    .where((r) => r.status != EditRequestStatus.pending)
                    .toList();
                return _RequestsList(requests: reviewed, showActions: false);
              },
            ),
            auditAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Error: $err')),
              data: (logs) => _AuditHistoryList(logs: logs),
            ),
          ],
        ),
      ),
    );
  }
}

class _RequestsList extends ConsumerWidget {
  const _RequestsList({
    required this.requests,
    required this.showActions,
  });

  final List<ProfileEditRequest> requests;
  final bool showActions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (requests.isEmpty) {
      return Center(
        child: Text(
          showActions
              ? 'No pending profile approval requests.'
              : 'No reviewed requests yet.',
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: requests.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
      itemBuilder: (context, index) {
        final req = requests[index];
        return _ApprovalRequestCard(request: req, showActions: showActions);
      },
    );
  }
}

class _ApprovalRequestCard extends ConsumerWidget {
  const _ApprovalRequestCard({
    required this.request,
    required this.showActions,
  });

  final ProfileEditRequest request;
  final bool showActions;

  Future<void> _handleDecision(
    BuildContext context,
    WidgetRef ref,
    EditRequestStatus decision,
  ) async {
    String? reason;
    if (decision == EditRequestStatus.rejected) {
      final ctrl = TextEditingController();
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Reject Profile Request'),
          content: TextField(
            controller: ctrl,
            decoration: const InputDecoration(
              labelText: 'Rejection Reason (Optional)',
              hintText: 'e.g. Please upload a clearer jersey photo',
            ),
            maxLines: 2,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Reject'),
            ),
          ],
        ),
      );
      reason = ctrl.text;
      ctrl.dispose();
      if (confirmed != true) return;
    }

    final ok = await ref
        .read(playerActionControllerProvider.notifier)
        .reviewEditRequest(
          requestId: request.id,
          decision: decision,
          rejectionReason: reason,
        );

    if (ok && context.mounted) {
      ref.invalidate(playersListProvider);
      ref.invalidate(playerDetailProvider(request.playerId));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Request ${decision.label.toLowerCase()} for ${request.playerName}.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isLoading = ref.watch(playerActionControllerProvider).isLoading;
    final dateText = request.submittedAt != null
        ? DateFormat('dd MMM yyyy, hh:mm a').format(request.submittedAt!)
        : 'Pending timestamp';

    final statusColor = switch (request.status) {
      EditRequestStatus.approved => AppColors.success,
      EditRequestStatus.rejected => AppColors.error,
      EditRequestStatus.pending => AppColors.warning,
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                PlayerAvatar(
                  name: request.playerName,
                  photoUrl: request.playerPhotoUrl,
                  size: 48,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        request.playerName,
                        style: theme.textTheme.titleMedium,
                      ),
                      Text(dateText, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    request.status.label,
                    style: TextStyle(
                      color: statusColor,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: AppSpacing.lg),
            ...request.changes.entries.map((entry) {
              final oldVal = request.previousValues[entry.key];
              final newVal = entry.value;
              if (entry.key == 'photoUrl') {
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Profile Photo Comparison (tap to inspect)',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _PhotoComparisonTile(
                              label: 'Current Approved',
                              imageRef: oldVal as String?,
                              playerName: request.playerName,
                            ),
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 8),
                            child: Icon(Icons.arrow_forward_rounded, size: 20),
                          ),
                          Expanded(
                            child: _PhotoComparisonTile(
                              label: 'Proposed New',
                              imageRef: newVal as String?,
                              playerName: request.playerName,
                              highlight: true,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.key,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Old: ${oldVal ?? '—'}',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: AppColors.error,
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            'New: ${newVal ?? '—'}',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: AppColors.success,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
            if (request.rejectionReason != null &&
                request.rejectionReason!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Rejection reason: ${request.rejectionReason}',
                style: const TextStyle(color: AppColors.error, fontSize: 13),
              ),
            ],
            if (showActions) ...[
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: isLoading
                          ? null
                          : () => _handleDecision(
                                context,
                                ref,
                                EditRequestStatus.rejected,
                              ),
                      icon: const Icon(Icons.close_rounded, color: AppColors.error),
                      label: const Text(
                        'Reject',
                        style: TextStyle(color: AppColors.error),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: isLoading
                          ? null
                          : () => _handleDecision(
                                context,
                                ref,
                                EditRequestStatus.approved,
                              ),
                      icon: const Icon(Icons.check_rounded),
                      label: const Text('Approve'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AuditHistoryList extends StatelessWidget {
  const _AuditHistoryList({required this.logs});
  final List<AuditLogEntry> logs;

  @override
  Widget build(BuildContext context) {
    if (logs.isEmpty) {
      return const Center(child: Text('No audit log entries yet.'));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: logs.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.xs),
      itemBuilder: (context, index) {
        final log = logs[index];
        final timeText = log.timestamp != null
            ? DateFormat('dd MMM yyyy, hh:mm a').format(log.timestamp!)
            : '';
        return Card(
          child: ListTile(
            leading: const Icon(Icons.history_rounded, color: AppColors.goldPrimary),
            title: Text(
              log.action,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
            subtitle: Text(
              'Target: ${log.targetUid ?? 'N/A'}'
              '${timeText.isNotEmpty ? '\n$timeText' : ''}',
            ),
          ),
        );
      },
    );
  }
}

class _PhotoComparisonTile extends StatelessWidget {
  const _PhotoComparisonTile({
    required this.label,
    required this.imageRef,
    required this.playerName,
    this.highlight = false,
  });

  final String label;
  final String? imageRef;
  final String playerName;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasImage = imageRef != null && imageRef!.isNotEmpty;

    return InkWell(
      onTap: !hasImage
          ? null
          : () {
              showDialog<void>(
                context: context,
                builder: (ctx) => Dialog(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppBar(
                        title: Text(label),
                        automaticallyImplyLeading: false,
                        actions: [
                          IconButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 360),
                        child: SignedNetworkImage(
                          imageRef: imageRef!,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.xs),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          border: Border.all(
            color: highlight
                ? AppColors.goldPrimary
                : theme.dividerColor,
            width: highlight ? 1.5 : 1,
          ),
        ),
        child: Column(
          children: [
            PlayerAvatar(
              name: playerName,
              photoUrl: imageRef,
              size: 56,
            ),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: highlight ? AppColors.goldPrimary : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
