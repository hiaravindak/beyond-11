import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../config/supabase_env_config.dart';

enum DistributionChannel {
  githubDirect,
  googlePlay,
  iosStore,
  other,
}

class InstalledAppInfo {
  const InstalledAppInfo({
    required this.versionName,
    required this.versionCode,
    required this.packageName,
    required this.channel,
    this.installerPackageName,
    this.signingCertSha256,
  });

  final String versionName;
  final int versionCode;
  final String packageName;
  final DistributionChannel channel;
  final String? installerPackageName;
  final String? signingCertSha256;
}

class RemoteReleaseMetadata {
  const RemoteReleaseMetadata({
    required this.latestVersionName,
    required this.latestVersionCode,
    required this.minSupportedVersionCode,
    required this.mandatory,
    required this.mandatoryReason,
    required this.apkUrl,
    required this.releaseNotes,
    required this.publishedAt,
    this.iosTestFlightUrl = '',
    this.iosAppStoreUrl = '',
  });

  final String latestVersionName;
  final int latestVersionCode;
  final int minSupportedVersionCode;
  final bool mandatory;
  final String mandatoryReason;
  final String apkUrl;
  final String releaseNotes;
  final String publishedAt;
  final String iosTestFlightUrl;
  final String iosAppStoreUrl;

  bool isUpdateAvailableFor(int currentVersionCode) =>
      latestVersionCode > currentVersionCode;

  bool isMandatoryFor(int currentVersionCode) =>
      mandatory || currentVersionCode < minSupportedVersionCode;

  factory RemoteReleaseMetadata.fromJson(Map<String, dynamic> json) {
    return RemoteReleaseMetadata(
      latestVersionName: json['latestVersionName'] as String? ?? '1.0.0',
      latestVersionCode: (json['latestVersionCode'] as num?)?.toInt() ?? 1,
      minSupportedVersionCode:
          (json['minSupportedVersionCode'] as num?)?.toInt() ?? 1,
      mandatory: json['mandatory'] as bool? ?? false,
      mandatoryReason: json['mandatoryReason'] as String? ?? '',
      apkUrl: json['apkUrl'] as String? ?? '',
      releaseNotes: json['releaseNotes'] as String? ?? '',
      publishedAt: json['publishedAt'] as String? ?? '',
      iosTestFlightUrl: json['iosTestFlightUrl'] as String? ?? '',
      iosAppStoreUrl: json['iosAppStoreUrl'] as String? ?? '',
    );
  }
}

enum ApkInstallStatus {
  launched,
  needsPermission,
  error,
}

class ApkInstallResult {
  const ApkInstallResult({
    required this.status,
    this.message,
  });

  final ApkInstallStatus status;
  final String? message;
}

class AvailableUpdate {
  const AvailableUpdate({
    required this.installed,
    required this.remote,
  });

  final InstalledAppInfo installed;
  final RemoteReleaseMetadata remote;

  bool get isMandatory =>
      remote.isMandatoryFor(installed.versionCode);
}

class AppUpdateService {
  AppUpdateService({
    String? metadataUrl,
    MethodChannel? channel,
  })  : _metadataUrl = metadataUrl ?? SupabaseEnvConfig.updateMetadataUrl,
        _channel = channel ?? const MethodChannel(_channelName);

  static const String _channelName = 'com.beyond11.beyond_11/updater';

  final String _metadataUrl;
  final MethodChannel _channel;
  int? _dismissedVersionCode;

  /// Tracks whether a live scoring session is active so mandatory update
  /// prompts do not interrupt ball-by-ball scoring mid-over.
  bool isLiveScoringActive = false;

  Future<InstalledAppInfo> getInstalledAppInfo() async {
    if (kIsWeb) {
      return const InstalledAppInfo(
        versionName: '1.0.0',
        versionCode: 1,
        packageName: 'com.beyond11.beyond_11',
        channel: DistributionChannel.other,
      );
    }

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return const InstalledAppInfo(
        versionName: '1.0.0',
        versionCode: 1,
        packageName: 'com.beyond11.beyond11',
        channel: DistributionChannel.iosStore,
      );
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        final raw = await _channel.invokeMapMethod<String, dynamic>('getAppInfo');
        if (raw != null) {
          final installer = raw['installerPackageName'] as String?;
          final channel = installer == 'com.android.vending'
              ? DistributionChannel.googlePlay
              : DistributionChannel.githubDirect;
          return InstalledAppInfo(
            versionName: raw['versionName'] as String? ?? '1.0.0',
            versionCode: (raw['versionCode'] as num?)?.toInt() ?? 1,
            packageName:
                raw['packageName'] as String? ?? 'com.beyond11.beyond_11',
            channel: channel,
            installerPackageName: installer,
            signingCertSha256: raw['signingCertSha256'] as String?,
          );
        }
      } catch (_) {
        // Fallback for widget tests where platform channel is not registered.
      }
      return const InstalledAppInfo(
        versionName: '1.0.0',
        versionCode: 1,
        packageName: 'com.beyond11.beyond_11',
        channel: DistributionChannel.githubDirect,
      );
    }

    return const InstalledAppInfo(
      versionName: '1.0.0',
      versionCode: 1,
      packageName: 'com.beyond11.beyond_11',
      channel: DistributionChannel.other,
    );
  }

  /// Fetches remote version metadata safely without throwing or blocking startup.
  Future<AvailableUpdate?> checkForUpdate({bool ignoreDismissed = false}) async {
    if (_metadataUrl.trim().isEmpty || isLiveScoringActive) return null;

    final uri = Uri.tryParse(_metadataUrl.trim());
    if (uri == null || !uri.hasScheme) return null;

    try {
      final installed = await getInstalledAppInfo();
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
      try {
        final req = await client.getUrl(uri);
        final res = await req.close().timeout(const Duration(seconds: 6));
        if (res.statusCode < 200 || res.statusCode >= 300) return null;
        final body = await res.transform(utf8.decoder).join();
        final jsonMap = jsonDecode(body) as Map<String, dynamic>;
        final remote = RemoteReleaseMetadata.fromJson(jsonMap);

        if (!remote.isUpdateAvailableFor(installed.versionCode)) {
          return null;
        }
        if (!ignoreDismissed &&
            !remote.isMandatoryFor(installed.versionCode) &&
            _dismissedVersionCode == remote.latestVersionCode) {
          return null;
        }

        return AvailableUpdate(installed: installed, remote: remote);
      } finally {
        client.close(force: true);
      }
    } catch (_) {
      // Offline, DNS failure, timeout, or invalid JSON must fail silently.
      return null;
    }
  }

  void dismissOptionalUpdate(int versionCode) {
    _dismissedVersionCode = versionCode;
  }

  /// Downloads the release APK, verifies its signing certificate matches the
  /// installed app, and hands off to the Android system package installer.
  Future<ApkInstallResult> downloadAndInstallApk(
    RemoteReleaseMetadata remote, {
    required void Function(double progress) onProgress,
  }) async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return const ApkInstallResult(
        status: ApkInstallStatus.error,
        message: 'Direct APK installation is only supported on Android.',
      );
    }

    final uri = Uri.tryParse(remote.apkUrl.trim());
    if (uri == null || !uri.hasScheme) {
      return const ApkInstallResult(
        status: ApkInstallStatus.error,
        message: 'Invalid APK download URL.',
      );
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.getUrl(uri);
      final res = await req.close().timeout(const Duration(seconds: 30));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        return ApkInstallResult(
          status: ApkInstallStatus.error,
          message: 'Download failed (HTTP ${res.statusCode}).',
        );
      }

      final cacheDir = await getTemporaryDirectory();
      final updatesDir = Directory('${cacheDir.path}/updates');
      if (!await updatesDir.exists()) {
        await updatesDir.create(recursive: true);
      }

      final targetFile = File(
        '${updatesDir.path}/beyond11-v${remote.latestVersionName}.apk',
      );
      final sink = targetFile.openWrite();
      final totalBytes = res.contentLength;
      var receivedBytes = 0;

      try {
        await for (final chunk in res) {
          sink.add(chunk);
          receivedBytes += chunk.length;
          if (totalBytes > 0) {
            onProgress((receivedBytes / totalBytes).clamp(0.0, 1.0));
          }
        }
        await sink.flush();
      } finally {
        await sink.close();
      }

      if (!await targetFile.exists() || await targetFile.length() == 0) {
        return const ApkInstallResult(
          status: ApkInstallStatus.error,
          message: 'Downloaded APK is empty or incomplete.',
        );
      }

      onProgress(1.0);

      final result = await _channel.invokeMapMethod<String, dynamic>(
        'verifyAndInstallApk',
        {'filePath': targetFile.path},
      );
      final statusStr = result?['status'] as String? ?? 'error';
      final message = result?['message'] as String?;

      return switch (statusStr) {
        'launched' => const ApkInstallResult(status: ApkInstallStatus.launched),
        'needs_permission' => ApkInstallResult(
            status: ApkInstallStatus.needsPermission,
            message: message,
          ),
        _ => ApkInstallResult(
            status: ApkInstallStatus.error,
            message: message ?? 'Unable to verify or launch APK installer.',
          ),
      };
    } catch (e) {
      return ApkInstallResult(
        status: ApkInstallStatus.error,
        message: 'Update download failed: $e',
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<void> openUnknownSourcesSettings() async {
    try {
      await _channel.invokeMethod<void>('openUnknownSourcesSettings');
    } catch (_) {}
  }

  Future<void> openPlayStore() async {
    try {
      await _channel.invokeMethod<void>('openPlayStore');
    } catch (_) {}
  }
}

final appUpdateServiceProvider = Provider<AppUpdateService>((ref) {
  return AppUpdateService();
});
