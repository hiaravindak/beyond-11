import 'dart:async';

import 'package:beyond_11/core/router/app_router.dart';
import 'package:beyond_11/features/auth/data/auth_repository.dart';
import 'package:beyond_11/features/auth/domain/app_user.dart';
import 'package:beyond_11/features/auth/domain/user_role.dart';
import 'package:beyond_11/features/auth/presentation/screens/login_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockSupabaseClient extends Mock implements SupabaseClient {}

class _MockGoTrueClient extends Mock implements GoTrueClient {}

class _FakePostgrestFilterBuilder extends Fake
    implements PostgrestFilterBuilder<dynamic> {
  @override
  Future<R> then<R>(
    FutureOr<R> Function(dynamic value) onValue, {
    Function? onError,
  }) {
    return Future<dynamic>.value(null).then(onValue, onError: onError);
  }
}

void main() {
  group('UserRole.fromClaim', () {
    test('returns superAdmin only for super_admin claim', () {
      expect(UserRole.fromClaim('super_admin'), UserRole.superAdmin);
      expect(UserRole.fromClaim('admin'), UserRole.player);
      expect(UserRole.fromClaim('player'), UserRole.player);
      expect(UserRole.fromClaim(null), UserRole.player);
      expect(UserRole.fromClaim(123), UserRole.player);
    });
  });

  group('AuthValidators', () {
    test('validates email addresses and passwords for Admin forms', () {
      expect(AuthValidators.validateEmail(''), isNotNull);
      expect(AuthValidators.validateEmail('ak@beyond11.com'), isNull);
      expect(AuthValidators.validatePassword('12345'), isNotNull);
      expect(AuthValidators.validatePassword('secret123'), isNull);
    });
  });

  group('resolveAuthRedirect', () {
    const adminUser = AppUser(
      uid: 'ak-uid',
      email: 'ak@beyond11.com',
      displayName: 'AK',
      role: UserRole.superAdmin,
      jerseyNumber: 33,
    );

    const playerUser = AppUser(
      uid: 'p1-uid',
      email: 'player@beyond11.com',
      displayName: 'Rohit',
      role: UserRole.player,
      jerseyNumber: 10,
    );

    test('redirects to /setup-required when backend is not ready', () {
      expect(
        resolveAuthRedirect(
          firebaseReady: false,
          isAuthLoading: false,
          user: null,
          currentLocation: '/login',
        ),
        '/setup-required',
      );
    });

    test('redirects unauthenticated user to /login', () {
      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthLoading: false,
          user: null,
          currentLocation: '/home',
        ),
        '/login',
      );
    });

    test('redirects Super Admin from /login to /admin', () {
      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthLoading: false,
          user: adminUser,
          currentLocation: '/login',
        ),
        '/admin',
      );
    });

    test('redirects Player from /login to /home', () {
      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthLoading: false,
          user: playerUser,
          currentLocation: '/login',
        ),
        '/home',
      );
    });

    test('blocks Player from accessing /admin and redirects to /home', () {
      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthLoading: false,
          user: playerUser,
          currentLocation: '/admin',
        ),
        '/home',
      );
    });

    test('holds at / while auth session is still restoring (no login flash)', () {
      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthLoading: true,
          user: null,
          currentLocation: '/',
        ),
        isNull,
      );
    });

    test('redirects restored Super Admin and Player from / to their dashboards', () {
      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthLoading: false,
          user: adminUser,
          currentLocation: '/',
        ),
        '/admin',
      );
      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthLoading: false,
          user: playerUser,
          currentLocation: '/',
        ),
        '/home',
      );
    });

    test('redirects unauthenticated cold start from / to /login', () {
      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthLoading: false,
          user: null,
          currentLocation: '/',
        ),
        '/login',
      );
    });
  });

  group('SupabaseAuthRepository session persistence', () {
    test('keeps cached session on transient RPC/network error without signOut', () async {
      final client = _MockSupabaseClient();
      final auth = _MockGoTrueClient();
      final user = User(
        id: 'u-player-1',
        appMetadata: const {'role': 'player', 'jersey_number': 7, 'is_active': true},
        userMetadata: const {'full_name': 'Kanth'},
        aud: 'authenticated',
        email: 'kanth@beyond11.com',
        createdAt: '2026-01-01T00:00:00Z',
      );
      final session = Session(
        accessToken: 'eyJhbGciOiJIUzI1NiJ9.eyJleHAiOjk5OTk5OTk5OTl9.sig',
        tokenType: 'bearer',
        expiresIn: 3600,
        refreshToken: 'refresh-tok',
        user: user,
      );

      when(() => client.auth).thenReturn(auth);
      when(() => auth.currentSession).thenReturn(session);
      when(() => auth.onAuthStateChange).thenAnswer(
        (_) => Stream<AuthState>.fromIterable([
          AuthState(AuthChangeEvent.initialSession, session),
        ]),
      );
      when(() => client.rpc('link_google_player_account')).thenAnswer(
        (_) => _FakePostgrestFilterBuilder(),
      );
      when(() => client.from(any())).thenThrow(Exception('Offline'));

      final repo = SupabaseAuthRepository(client: client);
      final emitted = await repo.authStateChanges().toList();

      expect(emitted.length, 1);
      expect(emitted.first?.uid, 'u-player-1');
      expect(emitted.first?.displayName, 'Kanth');
      verifyNever(() => auth.signOut());
    });

    test('signs out when server explicitly denies player account', () async {
      final client = _MockSupabaseClient();
      final auth = _MockGoTrueClient();
      final user = User(
        id: 'u-denied',
        appMetadata: const {'role': 'player'},
        userMetadata: const {'full_name': 'Unknown'},
        aud: 'authenticated',
        email: 'unknown@example.com',
        createdAt: '2026-01-01T00:00:00Z',
      );
      final session = Session(
        accessToken: 'eyJhbGciOiJIUzI1NiJ9.eyJleHAiOjk5OTk5OTk5OTl9.sig',
        tokenType: 'bearer',
        expiresIn: 3600,
        refreshToken: 'refresh-tok',
        user: user,
      );

      when(() => client.auth).thenReturn(auth);
      when(() => auth.currentSession).thenReturn(session);
      when(() => auth.onAuthStateChange).thenAnswer((_) => const Stream.empty());
      when(() => auth.signOut()).thenAnswer((_) async {});
      when(() => client.rpc('link_google_player_account')).thenThrow(
        const PostgrestException(
          message: 'Access denied: unknown@example.com is not registered in BEYOND 11.',
        ),
      );

      final repo = SupabaseAuthRepository(client: client);
      await expectLater(
        repo.authStateChanges(),
        emitsError(isA<AuthFailure>()),
      );
      verify(() => auth.signOut()).called(1);
    });
  });

  group('AuthValidators.validateOptionalEmail & error mapping', () {
    test('validates optional email format cleanly', () {
      expect(AuthValidators.validateOptionalEmail(''), isNull);
      expect(AuthValidators.validateOptionalEmail('   '), isNull);
      expect(
        AuthValidators.validateOptionalEmail('bad-email'),
        'Please enter a valid email address.',
      );
      expect(AuthValidators.validateOptionalEmail('player@beyond11.com'), isNull);
    });

    test('maps backend errors to clear user-facing messages', () {
      expect(
        SupabaseAuthRepository.mapAccountDenialMessage(
          'Access denied: foo@bar.com is not registered in BEYOND 11.',
        ),
        'This Google account is not authorized for BEYOND 11. Please contact the Super Admin.',
      );
      expect(
        SupabaseAuthRepository.mapAccountDenialMessage(
          'Verified Google email is required to link your BEYOND 11 account.',
        ),
        'Please verify your Google email address before continuing.',
      );
      expect(
        SupabaseAuthRepository.mapAccountDenialMessage(
          'Access denied: Your player profile is currently inactive.',
        ),
        'This player account is currently inactive. Please contact the Super Admin.',
      );
      expect(
        SupabaseAuthRepository.mapAccountDenialMessage(
          'This player profile is already linked to another account.',
        ),
        'This player account is already linked to another account.',
      );
    });
  });
}
