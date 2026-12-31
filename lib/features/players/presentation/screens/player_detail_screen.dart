import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/widgets/editorial_components.dart';
import '../../../../core/widgets/responsive_layout.dart';
import '../../../admin/presentation/screens/add_player_screen.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../auth/presentation/screens/change_password_screen.dart';
import '../../../statistics/presentation/providers/statistics_providers.dart';
import '../../domain/player_profile.dart';
import '../../domain/profile_edit_request.dart';
import '../providers/player_providers.dart';
import '../widgets/player_avatar.dart';
import 'edit_profile_request_screen.dart';

class PlayerDetailScreen extends ConsumerWidget {
  const PlayerDetailScreen({
    super.key,
    required this.playerId,
    this.embedded = false,
  });

  final String playerId;
  final bool embedded;

  static String _resolvePrivateEmail({
    required PrivatePlayerContact contact,
    required PlayerProfile player,
    required bool isOwner,
    required String? currentUserEmail,
  }) {
    final contactEmail = contact.email?.trim() ?? '';
    if (contactEmail.isNotEmpty) return contactEmail;

    final authorizedEmail = player.authorizedEmail?.trim() ?? '';
    if (authorizedEmail.isNotEmpty) return authorizedEmail;

    if (isOwner) {
      final ownerEmail = currentUserEmail?.trim() ?? '';
      if (ownerEmail.isNotEmpty) return ownerEmail;
    }

    return 'Pending';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentUser = ref.watch(authStateProvider).value;
    final playerAsync = ref.watch(playerDetailProvider(playerId));
    final isAdmin = currentUser?.role.isSuperAdmin ?? false;

    final body = playerAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error loading profile: $err')),
      data: (player) {
        if (player == null) {
          return const Center(child: Text('Player profile not found.'));
        }

        final isOwner = player.isOwnedBy(currentUser?.uid);
        final canSeePrivateContact = isOwner || isAdmin;

        // Pre-subscribe at the top of build so scrolling to the bottom of the
        // profile never creates late stream subscriptions or repeated loading.
        final contactAsync = canSeePrivateContact
            ? ref.watch(privateContactProvider(playerId))
            : const AsyncValue<PrivatePlayerContact>.data(
                PrivatePlayerContact(),
              );
        final myRequestsAsync = isOwner
            ? ref.watch(myEditRequestsProvider(playerId))
            : const AsyncValue<List<ProfileEditRequest>>.data([]);

        return ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            _HeroHeader(player: player),
            const SizedBox(height: AppSpacing.md),

            if (isOwner) ...[
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        final contact =
                            contactAsync.value ?? const PrivatePlayerContact();
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => EditProfileRequestScreen(
                              player: player,
                              contact: contact,
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.edit_note_rounded),
                      label: const Text('Request Profile Edit'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
            ],

            if (isAdmin) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!isOwner) ...[
                        Row(
                          children: [
                            const Icon(Icons.admin_panel_settings_outlined),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                player.isActive
                                    ? 'Account Active'
                                    : 'Account Disabled',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            Switch(
                              value: player.isActive,
                              onChanged: (val) async {
                                if (!val) {
                                  final confirm = await showDialog<bool>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: const Text('Deactivate Player?'),
                                      content: Text(
                                        'Deactivating ${player.displayName} prevents them from signing in or being selected for new Playing XIs. Historical match statistics are preserved.',
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.of(ctx).pop(false),
                                          child: const Text('Cancel'),
                                        ),
                                        FilledButton(
                                          onPressed: () =>
                                              Navigator.of(ctx).pop(true),
                                          child: const Text('Deactivate'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirm != true || !context.mounted) {
                                    return;
                                  }
                                }
                                await ref
                                    .read(playerActionControllerProvider.notifier)
                                    .setPlayerAccess(
                                      uid: player.id,
                                      isActive: val,
                                    );
                              },
                            ),
                          ],
                        ),
                        const Divider(height: 16),
                      ],
                      OutlinedButton.icon(
                        onPressed: () {
                          final contact = contactAsync.value;
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => AddPlayerScreen(
                                existingPlayer: player,
                                existingContact: contact,
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Edit Player Record (Admin)'),
                      ),
                      if (!isOwner) ...[
                        const SizedBox(height: AppSpacing.xs),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.error,
                            side: const BorderSide(color: AppColors.error),
                          ),
                          onPressed: () =>
                              _confirmAndDeletePlayer(context, ref, player),
                          icon: const Icon(Icons.delete_forever_outlined),
                          label: const Text('Delete Player'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ],

            _SectionCard(
              title: 'Player Bio & Style',
              children: [
                _InfoRow('Jersey Name', player.jerseyName),
                _InfoRow('Primary Role', player.primaryRole),
                _InfoRow('Batting Style', player.battingStyle),
                _InfoRow('Bowling Style', player.bowlingStyle),
                _InfoRow('Batting Position', player.battingPosition),
                if (player.dateOfBirth != null &&
                    player.dateOfBirth!.isNotEmpty)
                  _InfoRow('Date of Birth', player.dateOfBirth!),
                if (player.inspiration != null &&
                    player.inspiration!.isNotEmpty)
                  _InfoRow('Inspiration', player.inspiration!),
              ],
            ),
            const SizedBox(height: AppSpacing.md),

            _SectionCard(
              title: 'Career Statistics (Published Matches)',
              children: [
                Builder(
                  builder: (context) {
                    final career = ref.watch(playerCareerStatsProvider(player.id));
                    if (career == null || career.matchesPlayed == 0) {
                      return Column(
                        children: [
                          _InfoRow('Total Matches', '${player.totalMatches}'),
                          _InfoRow('Total Runs', '${player.totalRuns}'),
                          _InfoRow('Highest Score', '${player.highestScore}'),
                          _InfoRow(
                            'Batting Average',
                            player.battingAverage.toStringAsFixed(2),
                          ),
                          _InfoRow(
                            'Strike Rate',
                            player.strikeRate.toStringAsFixed(2),
                          ),
                          _InfoRow('Total Wickets', '${player.totalWickets}'),
                          _InfoRow(
                            'Bowling Average',
                            player.bowlingAverage.toStringAsFixed(2),
                          ),
                          _InfoRow(
                            'Economy Rate',
                            player.economyRate.toStringAsFixed(2),
                          ),
                          _InfoRow('Best Bowling', player.bestBowling),
                          _InfoRow('Total Catches', '${player.totalCatches}'),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _InfoRow('Matches Played', '${career.matchesPlayed}'),
                        _InfoRow('POTM Awards', '${career.potmAwards}'),
                        const Divider(),
                        _InfoRow('Innings / Not Outs', '${career.inningsBatted} / ${career.notOuts}'),
                        _InfoRow('Runs (Balls)', '${career.totalRuns} (${career.ballsFaced})'),
                        _InfoRow('Highest Score', career.highestScoreLabel),
                        _InfoRow('Batting Avg / SR', '${career.battingAverage.toStringAsFixed(2)} / ${career.strikeRate.toStringAsFixed(1)}'),
                        _InfoRow('4s / 6s', '${career.fours} / ${career.sixes}'),
                        _InfoRow('30s / 50s / 100s', '${career.thirties} / ${career.fifties} / ${career.hundreds}'),
                        const Divider(),
                        _InfoRow('Overs (Maidens)', '${career.oversBowledString} (${career.maidens})'),
                        _InfoRow('Wickets / Runs', '${career.totalWickets} / ${career.runsConceded}'),
                        _InfoRow('Best Bowling', career.bestBowlingLabel),
                        _InfoRow('Bowling Avg / Econ', '${career.bowlingAverage.toStringAsFixed(2)} / ${career.economyRate.toStringAsFixed(2)}'),
                        _InfoRow('3W / 5W Hauls', '${career.threeWicketHauls} / ${career.fiveWicketHauls}'),
                        const Divider(),
                        _InfoRow('Catches / Run Outs / St', '${career.catches} / ${career.runOuts} / ${career.stumpings}'),
                        if (career.matchHistory.isNotEmpty) ...[
                          const Divider(),
                          Text(
                            'Recent Match Performances',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: 6),
                          ...career.matchHistory.take(5).map(
                            (m) => Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text('vs ${m.opponent}'),
                                  Text(
                                    '${m.runsScored}(${m.ballsFaced}) • ${m.wicketsTaken}/${m.runsConceded}',
                                    style: const TextStyle(fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ],
            ),

            if (canSeePrivateContact) ...[
              const SizedBox(height: AppSpacing.md),
              if (contactAsync.isLoading && !contactAsync.hasValue)
                const LinearProgressIndicator()
              else if (contactAsync.hasValue)
                _SectionCard(
                  title: 'Private Contact Information',
                  children: [
                    _InfoRow(
                      'Email',
                      _resolvePrivateEmail(
                        contact: contactAsync.value!,
                        player: player,
                        isOwner: isOwner,
                        currentUserEmail: currentUser?.email,
                      ),
                    ),
                    _InfoRow('Phone', contactAsync.value!.phone ?? 'Pending'),
                    _InfoRow(
                      'Emergency Contact',
                      contactAsync.value!.emergencyContact ?? 'Not set',
                    ),
                  ],
                ),
            ],

            if (isOwner) ...[
              const SizedBox(height: AppSpacing.md),
              _SectionCard(
                title: 'Security',
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.lock_outline_rounded,
                      color: AppColors.goldPrimary,
                    ),
                    title: const Text('Change Password'),
                    subtitle: const Text(
                      'Update your BEYOND 11 login password',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ChangePasswordScreen(),
                        ),
                      );
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.logout_rounded,
                      color: AppColors.error,
                    ),
                    title: const Text('Log Out'),
                    subtitle: const Text(
                      'Sign out of your BEYOND 11 session',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => confirmAndSignOut(context, ref),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              _MyEditRequestsSection(requestsAsync: myRequestsAsync),
            ],
          ],
        );
      },
    );

    final wrappedBody = ResponsiveContent(
      maxWidth: 820,
      child: body,
    );

    if (embedded) return wrappedBody;

    return Scaffold(
      appBar: AppBar(title: const Text('Player Profile')),
      body: wrappedBody,
    );
  }

  Future<void> _confirmAndDeletePlayer(
    BuildContext context,
    WidgetRef ref,
    PlayerProfile player,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${player.displayName}?'),
        content: Text(
          'Permanently delete ${player.displayName} (#${player.formattedJerseyNumber})? '
          'This removes their profile, private contact details, and pending edit requests. '
          'Players with historical match records cannot be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete Player'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final ok = await ref
        .read(playerActionControllerProvider.notifier)
        .deletePlayer(player.id);
    if (!context.mounted) return;

    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${player.displayName} permanently deleted.'),
        ),
      );
      if (!embedded && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    } else {
      final errMsg = ref.read(playerActionControllerProvider).error?.toString() ??
          'Unable to delete player.';
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Cannot Delete Player'),
          content: Text(errMsg),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  }
}

class _HeroHeader extends StatelessWidget {
  const _HeroHeader({required this.player});
  final PlayerProfile player;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: AppColors.navyPrimary,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(
          children: [
            PlayerAvatar(
              name: player.displayName,
              photoUrl: player.photoUrl,
              jerseyNumber: player.jerseyNumber,
              size: 84,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    player.displayName,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${player.jerseyName.toUpperCase()} • #${player.formattedJerseyNumber}',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: AppColors.goldBright,
                    ),
                  ),
                  if (!player.hasFullName) ...[
                    const SizedBox(height: 4),
                    const StatusBadge(
                      label: 'Full Name Pending',
                      color: AppColors.warning,
                    ),
                  ],
                  const SizedBox(height: AppSpacing.xs),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      player.primaryRole,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: Colors.white,
                      ),
                    ),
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

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleMedium),
            const Divider(height: AppSpacing.lg),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: theme.textTheme.bodyMedium),
          ),
          const SizedBox(width: AppSpacing.sm),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MyEditRequestsSection extends StatelessWidget {
  const _MyEditRequestsSection({required this.requestsAsync});
  final AsyncValue<List<ProfileEditRequest>> requestsAsync;

  @override
  Widget build(BuildContext context) {
    return requestsAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (requests) {
        if (requests.isEmpty) return const SizedBox.shrink();
        return _SectionCard(
          title: 'My Profile Edit Requests',
          children: requests.map((req) {
            final statusColor = switch (req.status) {
              EditRequestStatus.approved => AppColors.success,
              EditRequestStatus.rejected => AppColors.error,
              EditRequestStatus.pending => AppColors.warning,
            };
            final dateText = req.submittedAt != null
                ? DateFormat('dd MMM yyyy').format(req.submittedAt!)
                : 'Just now';
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${req.changes.keys.join(', ')} • $dateText',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          req.status.label,
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (req.rejectionReason != null &&
                      req.rejectionReason!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Reason: ${req.rejectionReason}',
                        style: const TextStyle(
                          color: AppColors.error,
                          fontSize: 12,
                        ),
                      ),
                    ),
                ],
              ),
            );
          }).toList(),
        );
      },
    );
  }
}
