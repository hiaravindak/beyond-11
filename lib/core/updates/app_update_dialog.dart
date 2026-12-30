import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'app_update_service.dart';

/// Clean BEYOND 11 update prompt supporting GitHub Direct APK, Google Play,
/// and iOS TestFlight/App Store guidance without interrupting active scoring.
class AppUpdatePromptDialog extends StatefulWidget {
  const AppUpdatePromptDialog({
    super.key,
    required this.update,
    required this.service,
  });

  final AvailableUpdate update;
  final AppUpdateService service;

  static Future<void> showIfAvailable(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final service = ref.read(appUpdateServiceProvider);
    final available = await service.checkForUpdate();
    if (available == null || !context.mounted) return;
    if (service.isLiveScoringActive) return;

    await showDialog<void>(
      context: context,
      barrierDismissible: !available.isMandatory,
      builder: (_) => AppUpdatePromptDialog(
        update: available,
        service: service,
      ),
    );
  }

  @override
  State<AppUpdatePromptDialog> createState() => _AppUpdatePromptDialogState();
}

class _AppUpdatePromptDialogState extends State<AppUpdatePromptDialog> {
  bool _downloading = false;
  double _progress = 0;
  String? _statusMessage;
  bool _needsUnknownSourcesPermission = false;

  Future<void> _handleUpdateAction() async {
    final channel = widget.update.installed.channel;
    if (channel == DistributionChannel.googlePlay) {
      await widget.service.openPlayStore();
      return;
    }
    if (channel == DistributionChannel.iosStore) {
      if (mounted) {
        setState(() {
          _statusMessage =
              'Open Apple TestFlight or the App Store to install BEYOND 11 v${widget.update.remote.latestVersionName}.';
        });
      }
      return;
    }

    setState(() {
      _downloading = true;
      _progress = 0;
      _statusMessage = null;
      _needsUnknownSourcesPermission = false;
    });

    final result = await widget.service.downloadAndInstallApk(
      widget.update.remote,
      onProgress: (p) {
        if (mounted) setState(() => _progress = p);
      },
    );

    if (!mounted) return;
    setState(() {
      _downloading = false;
      switch (result.status) {
        case ApkInstallStatus.launched:
          _statusMessage =
              'Installer opened. Confirm installation in Android to complete the update.';
        case ApkInstallStatus.needsPermission:
          _needsUnknownSourcesPermission = true;
          _statusMessage = result.message ??
              'Enable "Install unknown apps" for BEYOND 11 in Android Settings, then tap Update Now again.';
        case ApkInstallStatus.error:
          _statusMessage = result.message ?? 'Update could not be installed.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final remote = widget.update.remote;
    final installed = widget.update.installed;
    final isMandatory = widget.update.isMandatory;
    final isPlay = installed.channel == DistributionChannel.googlePlay;
    final isIos = installed.channel == DistributionChannel.iosStore;

    return PopScope(
      canPop: !isMandatory && !_downloading,
      child: AlertDialog(
        title: Row(
          children: [
            const Icon(
              Icons.system_update_rounded,
              color: AppColors.goldPrimary,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                isMandatory ? 'Update Required' : 'Update Available',
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Installed: v${installed.versionName} (${installed.versionCode})\n'
                'Available: v${remote.latestVersionName} (${remote.latestVersionCode})',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              if (isMandatory && remote.mandatoryReason.trim().isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  remote.mandatoryReason,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.error,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ],
              if (remote.releaseNotes.trim().isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  'What\'s New',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  remote.releaseNotes,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              if (_downloading) ...[
                const SizedBox(height: AppSpacing.md),
                LinearProgressIndicator(
                  value: _progress > 0 ? _progress : null,
                  color: AppColors.goldPrimary,
                ),
                const SizedBox(height: 6),
                Text(
                  'Downloading update… ${(_progress * 100).round()}%',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              if (_statusMessage != null) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  _statusMessage!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: _needsUnknownSourcesPermission
                            ? AppColors.warning
                            : AppColors.lightTextSecondary,
                      ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          if (!isMandatory && !_downloading)
            TextButton(
              onPressed: () {
                widget.service.dismissOptionalUpdate(remote.latestVersionCode);
                Navigator.of(context).pop();
              },
              child: const Text('Later'),
            ),
          if (_needsUnknownSourcesPermission)
            OutlinedButton(
              onPressed: () => widget.service.openUnknownSourcesSettings(),
              child: const Text('Open Settings'),
            ),
          FilledButton(
            onPressed: _downloading ? null : _handleUpdateAction,
            child: Text(
              isPlay
                  ? 'Update on Play Store'
                  : isIos
                      ? 'How to Update'
                      : 'Update Now',
            ),
          ),
        ],
      ),
    );
  }
}
