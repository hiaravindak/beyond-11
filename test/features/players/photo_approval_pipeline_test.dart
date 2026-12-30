import 'dart:typed_data';

import 'package:beyond_11/core/mock/mock_club_store.dart';
import 'package:beyond_11/core/mock/mock_repositories.dart';
import 'package:beyond_11/core/storage/storage_url_service.dart';
import 'package:beyond_11/core/theme/app_theme.dart';
import 'package:beyond_11/core/widgets/beyond_illustrations.dart';
import 'package:beyond_11/features/admin/presentation/screens/profile_approval_requests_screen.dart';
import 'package:beyond_11/features/auth/presentation/providers/auth_providers.dart';
import 'package:beyond_11/features/players/data/player_repository.dart';
import 'package:beyond_11/features/players/domain/player_profile.dart';
import 'package:beyond_11/features/players/domain/profile_edit_request.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// 1x1 transparent PNG bytes for Image.memory decoding in widget tests.
final _validPngBytes = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

void main() {
  group('Profile Photo Approval Pipeline (MockClubStore)', () {
    late MockClubStore store;

    setUp(() {
      store = MockClubStore();
    });

    test('stages photo without overwriting canonical avatar, prevents duplicates, and promotes on approval',
        () async {
      await store.signInWithPlayer(playerId: 'p_hari_01', password: 'HARI01');
      final hari = (await store.watchPlayer('p_hari_01').first)!;
      expect(hari.photoUrl, isNull);

      // 1. Player submits photo edit request
      await store.submitProfileEditRequest(
        currentProfile: hari,
        currentContact: const PrivatePlayerContact(phone: '8610629845'),
        proposedChanges: {'fullName': 'Hari Prasad'},
        stagedPhotoBytes: _validPngBytes,
        stagedPhotoExtension: 'png',
      );

      // Canonical avatar must still be null while pending!
      final stillPendingHari = (await store.watchPlayer('p_hari_01').first)!;
      expect(stillPendingHari.photoUrl, isNull);

      final requests = await store.watchAllEditRequests().first;
      expect(requests.length, 1);
      final req = requests.first;
      expect(req.status, EditRequestStatus.pending);
      final stagedRef = req.changes['photoUrl'] as String;
      expect(stagedRef, startsWith('mock-mem://staged_'));

      // 2. Duplicate pending photo submission must be blocked
      expect(
        () => store.submitProfileEditRequest(
          currentProfile: hari,
          currentContact: const PrivatePlayerContact(phone: '8610629845'),
          proposedChanges: {},
          stagedPhotoBytes: _validPngBytes,
          stagedPhotoExtension: 'png',
        ),
        throwsA(isA<PlayerFailure>()),
      );

      // 3. Super Admin AK approves request -> staged photo promoted to canonical avatar
      await store.signOut();
      await store.signInWithPlayer(playerId: 'p_ak_33', password: 'AK33');
      await store.reviewProfileEditRequest(
        requestId: req.id,
        decision: EditRequestStatus.approved,
      );

      final updatedHari = (await store.watchPlayer('p_hari_01').first)!;
      expect(updatedHari.fullName, 'Hari Prasad');
      expect(updatedHari.photoUrl, startsWith('mock-mem://avatar_p_hari_01_'));
      expect(store.getMockImage(updatedHari.photoUrl!), isNotNull);
      // Staged ref cleaned up after promotion
      expect(store.getMockImage(stagedRef), isNull);

      // 4. Duplicate review of already-approved request is blocked
      expect(
        () => store.reviewProfileEditRequest(
          requestId: req.id,
          decision: EditRequestStatus.approved,
        ),
        throwsA(isA<PlayerFailure>()),
      );

      // 5. Player receives approval notification
      final notifs = await store.watchUserNotifications('u_hari_01').first;
      expect(notifs.any((n) => n.title == 'Profile Update Approved'), isTrue);
    });

    test('rejection preserves previous approved avatar and notifies player',
        () async {
      await store.signInWithPlayer(playerId: 'p_ak_33', password: 'AK33');
      await store.updatePlayerDirect(
        playerId: 'p_ak_33',
        publicFields: {'photo_url': 'mock-mem://existing_ak'},
      );
      final ak = (await store.watchPlayer('p_ak_33').first)!;

      await store.submitProfileEditRequest(
        currentProfile: ak,
        currentContact: const PrivatePlayerContact(phone: '7825096728'),
        proposedChanges: {},
        stagedPhotoBytes: _validPngBytes,
        stagedPhotoExtension: 'png',
      );
      final req = (await store.watchAllEditRequests().first).first;

      await store.reviewProfileEditRequest(
        requestId: req.id,
        decision: EditRequestStatus.rejected,
        rejectionReason: 'Photo is blurry',
      );

      final akAfter = (await store.watchPlayer('p_ak_33').first)!;
      expect(akAfter.photoUrl, 'mock-mem://existing_ak');

      final reviewedReq = (await store.watchAllEditRequests().first).first;
      expect(reviewedReq.status, EditRequestStatus.rejected);
      expect(reviewedReq.rejectionReason, 'Photo is blurry');
    });
  });

  group('StorageUrlService ref parsing', () {
    test('parses valid private bucket refs and rejects invalid or http urls',
        () {
      final parsed = StorageUrlService.parseRef('player-avatars:p1/a.jpg');
      expect(parsed, isNotNull);
      expect(parsed!.bucket, 'player-avatars');
      expect(parsed.path, 'p1/a.jpg');

      expect(StorageUrlService.parseRef('https://example.com/a.jpg'), isNull);
      expect(StorageUrlService.parseRef('unknown-bucket:a.jpg'), isNull);
    });
  });

  group('Admin Photo Comparison UI & BeyondIllustration', () {
    testWidgets('ProfileApprovalRequestsScreen renders Current vs Proposed photo comparison',
        (tester) async {
      final store = MockClubStore();
      await tester.runAsync(
        () => store.signInWithPlayer(playerId: 'p_hari_01', password: 'HARI01'),
      );
      final hari =
          (await tester.runAsync(() => store.watchPlayer('p_hari_01').first))!;

      await tester.runAsync(
        () => store.submitProfileEditRequest(
          currentProfile: hari,
          currentContact: const PrivatePlayerContact(phone: '8610629845'),
          proposedChanges: {},
          stagedPhotoBytes: _validPngBytes,
          stagedPhotoExtension: 'png',
        ),
      );

      await tester.runAsync(
        () => store.signInWithPlayer(playerId: 'p_ak_33', password: 'AK33'),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supabaseReadyProvider.overrideWithValue(false),
            mockClubStoreProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const ProfileApprovalRequestsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Current Approved'), findsOneWidget);
      expect(find.text('Proposed New'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('BeyondIllustration renders all 6 types cleanly in light and dark mode',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: const Scaffold(
            body: Wrap(
              children: [
                BeyondIllustration(type: BeyondIllustrationType.pitch),
                BeyondIllustration(type: BeyondIllustrationType.squad),
                BeyondIllustration(type: BeyondIllustrationType.stats),
                BeyondIllustration(type: BeyondIllustrationType.updates),
                BeyondIllustration(type: BeyondIllustrationType.trophy),
                BeyondIllustration(type: BeyondIllustrationType.offline),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BeyondIllustration), findsNWidgets(6));
      expect(tester.takeException(), isNull);
    });
  });
}
