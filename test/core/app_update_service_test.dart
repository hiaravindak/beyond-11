import 'package:beyond_11/core/theme/app_theme.dart';
import 'package:beyond_11/core/updates/app_update_dialog.dart';
import 'package:beyond_11/core/updates/app_update_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('AppUpdateService & RemoteReleaseMetadata', () {
    test('parses metadata and compares version codes reliably', () {
      final meta = RemoteReleaseMetadata.fromJson(const {
        'latestVersionName': '1.1.0',
        'latestVersionCode': 10,
        'minSupportedVersionCode': 5,
        'mandatory': false,
        'mandatoryReason': 'Critical live scoring fix',
        'apkUrl':
            'https://github.com/beyond11/app/releases/download/v1.1.0/app.apk',
        'releaseNotes': 'Improved scoring & PDF export.',
        'publishedAt': '2026-12-30T14:00:00Z',
      });

      expect(meta.isUpdateAvailableFor(9), isTrue);
      expect(meta.isUpdateAvailableFor(10), isFalse);
      expect(meta.isUpdateAvailableFor(11), isFalse);

      // Version code 4 < minSupportedVersionCode 5 => mandatory
      expect(meta.isMandatoryFor(4), isTrue);
      expect(meta.isMandatoryFor(5), isFalse);
    });

    test('checkForUpdate returns null gracefully when offline or unconfigured',
        () async {
      final emptyService = AppUpdateService(metadataUrl: '');
      expect(await emptyService.checkForUpdate(), isNull);

      final unreachableService = AppUpdateService(
        metadataUrl: 'http://127.0.0.1:1/nonexistent-version.json',
      );
      expect(await unreachableService.checkForUpdate(), isNull);
    });

    test('checkForUpdate skips while live scoring is active', () async {
      final service = AppUpdateService(
        metadataUrl: 'https://example.com/version.json',
      )..isLiveScoringActive = true;
      expect(await service.checkForUpdate(), isNull);
    });

    testWidgets('AppUpdatePromptDialog renders optional and mandatory modes',
        (tester) async {
      final service = AppUpdateService(metadataUrl: '');
      const installed = InstalledAppInfo(
        versionName: '1.0.0',
        versionCode: 1,
        packageName: 'com.beyond11.beyond_11',
        channel: DistributionChannel.githubDirect,
      );

      // Optional update shows Later & Update Now
      final optional = AvailableUpdate(
        installed: installed,
        remote: RemoteReleaseMetadata.fromJson(const {
          'latestVersionName': '1.0.1',
          'latestVersionCode': 2,
          'minSupportedVersionCode': 1,
          'mandatory': false,
          'apkUrl': 'https://example.com/app.apk',
          'releaseNotes': 'Bug fixes and performance polish.',
        }),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: AppUpdatePromptDialog(update: optional, service: service),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Update Available'), findsOneWidget);
      expect(find.text('Later'), findsOneWidget);
      expect(find.text('Update Now'), findsOneWidget);

      // Mandatory update hides Later and explains reason
      final mandatory = AvailableUpdate(
        installed: installed,
        remote: RemoteReleaseMetadata.fromJson(const {
          'latestVersionName': '2.0.0',
          'latestVersionCode': 3,
          'minSupportedVersionCode': 3,
          'mandatory': true,
          'mandatoryReason': 'Required security & schema compatibility update.',
          'apkUrl': 'https://example.com/app.apk',
          'releaseNotes': 'Major release.',
        }),
      );

      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          theme: AppTheme.light,
          home: Scaffold(
            body: AppUpdatePromptDialog(update: mandatory, service: service),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Update Required'), findsOneWidget);
      expect(find.text('Later'), findsNothing);
      expect(
        find.text('Required security & schema compatibility update.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
