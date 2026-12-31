import 'dart:async';

import 'package:beyond_11/core/notifications/push_notification_service.dart';
import 'package:beyond_11/core/router/app_router.dart';
import 'package:beyond_11/features/auth/data/auth_repository.dart';
import 'package:beyond_11/features/auth/domain/app_user.dart';
import 'package:beyond_11/features/auth/domain/user_role.dart';
import 'package:beyond_11/features/auth/presentation/providers/auth_providers.dart';
import 'package:beyond_11/features/auth/presentation/screens/login_screen.dart';
import 'package:beyond_11/main.dart' show canHandleNotificationTap;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockSupabaseClient extends Mock implements SupabaseClient {}

class _MockGoTrueClient extends Mock implements GoTrueClient {}

class _FakePostgrestTransformBuilder<T> extends Fake
    implements PostgrestTransformBuilder<T> {
  _FakePostgrestTransformBuilder(this._value);
  final T _value;

  @override
  Future<R> then<R>(
    FutureOr<R> Function(T value) onValue, {
    Function? onError,
  }) {
    return Future<T>.value(_value).then(onValue, onError: onError);
  }
}

class _FakePostgrestFilterBuilder extends Fake
    implements PostgrestFilterBuilder<List<Map<String, dynamic>>> {
  _FakePostgrestFilterBuilder({this.singleRow});
  final Map<String, dynamic>? singleRow;

  @override
  PostgrestFilterBuilder<List<Map<String, dynamic>>> eq(
    String column,
    Object value,
  ) =>
      this;

  @override
  PostgrestTransformBuilder<Map<String, dynamic>?> maybeSingle() =>
      _FakePostgrestTransformBuilder<Map<String, dynamic>?>(singleRow);

  @override
  Future<R> then<R>(
    FutureOr<R> Function(List<Map<String, dynamic>> value) onValue, {
    Function? onError,
  }) {
    return Future<List<Map<String, dynamic>>>.value(const [])
        .then(onValue, onError: onError);
  }
}

class _FakeSupabaseQueryBuilder extends Fake implements SupabaseQueryBuilder {
  _FakeSupabaseQueryBuilder({this.singleRow});
  final Map<String, dynamic>? singleRow;

  @override
  PostgrestFilterBuilder<List<Map<String, dynamic>>> select([
    String columns = '*',
  ]) =>
      _FakePostgrestFilterBuilder(singleRow: singleRow);
}

class _FakeRpcBuilder extends Fake implements PostgrestFilterBuilder<dynamic> {
  @override
  Future<R> then<R>(
    FutureOr<R> Function(dynamic value) onValue, {
    Function? onError,
  }) {
    return Future<dynamic>.value(null).then(onValue, onError: onError);
  }
}

class _DelayedRpcBuilder extends Fake implements PostgrestFilterBuilder<dynamic> {
  _DelayedRpcBuilder(this._future);
  final Future<dynamic> _future;

  @override
  Future<R> then<R>(
    FutureOr<R> Function(dynamic value) onValue, {
    Function? onError,
  }) {
    return _future.then(onValue, onError: onError);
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

    test('allows verified player to access /home and blocks /admin', () {
      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthLoading: false,
          user: playerUser,
          currentLocation: '/home',
        ),
        isNull,
      );
      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthLoading: false,
          user: playerUser,
          currentLocation: '/verify-account',
        ),
        '/home',
      );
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

    test('allows verified Super Admin to access /admin', () {
      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthLoading: false,
          user: adminUser,
          currentLocation: '/admin',
        ),
        isNull,
      );
      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthLoading: false,
          user: adminUser,
          currentLocation: '/verify-account',
        ),
        '/admin',
      );
    });

    test('redirects unverified player away from /home and /admin to /verify-account', () {
      final unverifiedPlayer = playerUser.copyWith(isAccountStatusVerified: false);

      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthLoading: false,
          user: unverifiedPlayer,
          currentLocation: '/home',
        ),
        '/verify-account',
      );
      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthLoading: false,
          user: unverifiedPlayer,
          currentLocation: '/admin',
        ),
        '/verify-account',
      );
      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthLoading: false,
          user: unverifiedPlayer,
          currentLocation: '/',
        ),
        '/verify-account',
      );
      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthLoading: false,
          user: unverifiedPlayer,
          currentLocation: '/verify-account',
        ),
        isNull,
      );
    });

    test('redirects unverified Super Admin away from /admin and /home to /verify-account', () {
      final unverifiedAdmin = adminUser.copyWith(isAccountStatusVerified: false);

      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthLoading: false,
          user: unverifiedAdmin,
          currentLocation: '/admin',
        ),
        '/verify-account',
      );
      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthLoading: false,
          user: unverifiedAdmin,
          currentLocation: '/home',
        ),
        '/verify-account',
      );
      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthLoading: false,
          user: unverifiedAdmin,
          currentLocation: '/verify-account',
        ),
        isNull,
      );
    });

    test('preserves mock-mode compatibility without blocking on server verification', () {
      final mockUnverified = playerUser.copyWith(isAccountStatusVerified: false);
      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthLoading: false,
          user: mockUnverified,
          currentLocation: '/home',
          isMockMode: true,
        ),
        isNull,
      );
      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthLoading: false,
          user: adminUser.copyWith(isAccountStatusVerified: false),
          currentLocation: '/admin',
          isMockMode: true,
        ),
        isNull,
      );
    });

    test('retryVerification recovers from offline unverified session and refreshes router', () async {
      final client = _MockSupabaseClient();
      final auth = _MockGoTrueClient();
      final user = User(
        id: 'u-recover',
        appMetadata: const {'role': 'player', 'jersey_number': 7},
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

      final authController = StreamController<AuthState>();
      addTearDown(authController.close);

      var linkAttempts = 0;
      when(() => client.auth).thenReturn(auth);
      when(() => auth.currentSession).thenReturn(session);
      when(() => auth.onAuthStateChange).thenAnswer((_) => authController.stream);
      when(() => client.rpc('link_google_player_account')).thenAnswer((_) {
        linkAttempts++;
        if (linkAttempts <= 2) {
          throw Exception('Offline');
        }
        return _FakeRpcBuilder();
      });
      when(() => client.from(any())).thenAnswer((_) {
        if (linkAttempts <= 2) {
          throw Exception('Offline');
        }
        return _FakeSupabaseQueryBuilder(
          singleRow: const {
            'id': 'u-recover',
            'email': 'kanth@beyond11.com',
            'display_name': 'Kanth',
            'jersey_number': 7,
            'is_active': true,
          },
        );
      });

      final repo = SupabaseAuthRepository(client: client);
      final container = ProviderContainer(
        overrides: [
          supabaseReadyProvider.overrideWithValue(true),
          isMockModeProvider.overrideWithValue(false),
          authRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(() {
        repo.dispose();
        container.dispose();
      });

      container.listen(authStateProvider, (_, _) {});
      container.listen(authErrorProvider, (_, _) {});
      final router = container.read(appRouterProvider);
      var routerRefreshCount = 0;
      router.routeInformationProvider.addListener(() => routerRefreshCount++);

      final initial = await container.read(authStateProvider.future);
      expect(initial?.isAccountStatusVerified, isFalse);
      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthLoading: false,
          user: initial,
          currentLocation: '/home',
        ),
        '/verify-account',
      );

      // Retry while still offline: keeps user on /verify-account with retry error.
      final offlineOk =
          await container.read(authControllerProvider.notifier).retryVerification();
      expect(offlineOk, isFalse);
      expect(
        container.read(authErrorProvider),
        'Still unable to verify your account with the server. Please check your internet connection and try again.',
      );

      // Server comes back online: retryVerification resolves verified session and triggers router refresh.
      final onlineOk =
          await container.read(authControllerProvider.notifier).retryVerification();
      expect(
        onlineOk,
        isTrue,
        reason: 'authError=${container.read(authErrorProvider)}, '
            'ctrlError=${container.read(authControllerProvider).error}',
      );

      final recovered = container.read(authStateProvider).value;
      expect(recovered?.isAccountStatusVerified, isTrue);
      expect(
        resolveAuthRedirect(
          firebaseReady: true,
          isAuthLoading: false,
          user: recovered,
          currentLocation: '/verify-account',
        ),
        '/home',
      );
      expect(routerRefreshCount, greaterThan(0));
      verifyNever(() => auth.signOut());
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
        (_) => _FakeRpcBuilder(),
      );
      when(() => client.from(any())).thenThrow(Exception('Offline'));

      final repo = SupabaseAuthRepository(client: client);
      final emitted = await repo.authStateChanges().toList();

      expect(emitted.length, 1);
      expect(emitted.first?.uid, 'u-player-1');
      expect(emitted.first?.displayName, 'Kanth');
      expect(emitted.first?.isAccountStatusVerified, isFalse);
      verifyNever(() => auth.signOut());
    });

    test('signs out and emits persistent error without terminating stream when server denies account', () async {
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
      addTearDown(repo.dispose);

      final errors = <String>[];
      final errSub = repo.authErrorStream.listen(errors.add);
      addTearDown(errSub.cancel);

      final emitted = await repo.authStateChanges().toList();

      expect(emitted, [null]);
      expect(errors, [
        'This Google account is not authorized for BEYOND 11. Please contact the Super Admin.',
      ]);
      verify(() => auth.signOut()).called(1);
    });

    test('survives OAuth callback AuthException and signedOut, then resolves subsequent signedIn', () async {
      final client = _MockSupabaseClient();
      final auth = _MockGoTrueClient();
      final authController = StreamController<AuthState>();
      addTearDown(authController.close);

      final validUser = User(
        id: 'u-valid-1',
        appMetadata: const {'role': 'player', 'jersey_number': 11, 'is_active': true},
        userMetadata: const {'full_name': 'Aravind'},
        aud: 'authenticated',
        email: 'aravind@beyond11.com',
        createdAt: '2026-01-01T00:00:00Z',
      );
      final validSession = Session(
        accessToken: 'eyJhbGciOiJIUzI1NiJ9.eyJleHAiOjk5OTk5OTk5OTl9.sig',
        tokenType: 'bearer',
        expiresIn: 3600,
        refreshToken: 'refresh-tok',
        user: validUser,
      );

      when(() => client.auth).thenReturn(auth);
      when(() => auth.currentSession).thenReturn(null);
      when(() => auth.onAuthStateChange).thenAnswer((_) => authController.stream);
      when(() => client.rpc('link_google_player_account')).thenAnswer(
        (_) => _FakeRpcBuilder(),
      );
      when(() => client.from(any())).thenThrow(Exception('Offline'));

      final repo = SupabaseAuthRepository(client: client);
      addTearDown(repo.dispose);

      final emitted = <AppUser?>[];
      final errors = <String>[];
      final sub = repo.authStateChanges().listen(emitted.add);
      final errSub = repo.authErrorStream.listen(errors.add);
      addTearDown(sub.cancel);
      addTearDown(errSub.cancel);

      await Future<void>.delayed(Duration.zero);
      // 1. OAuth callback emits an AuthException -> stream must NOT terminate.
      authController.addError(
        const AuthException('access_denied', code: 'access_denied'),
      );
      await Future<void>.delayed(Duration.zero);

      // 2. signedOut event arrives -> stream emits null, error list unchanged.
      authController.add(const AuthState(AuthChangeEvent.signedOut, null));
      await Future<void>.delayed(Duration.zero);

      // 3. Subsequent valid signedIn event still resolves AppUser.
      authController.add(AuthState(AuthChangeEvent.signedIn, validSession));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(errors, ['Google Sign-In was cancelled or access was denied.']);
      expect(emitted.last?.uid, 'u-valid-1');
    });

    test('coalesces repeated auth events without duplicate link_google_player_account calls', () async {
      final client = _MockSupabaseClient();
      final auth = _MockGoTrueClient();
      final authController = StreamController<AuthState>();
      addTearDown(authController.close);

      final user = User(
        id: 'u-repeat',
        appMetadata: const {'role': 'player', 'is_active': true},
        userMetadata: const {'full_name': 'Repeat'},
        aud: 'authenticated',
        email: 'repeat@beyond11.com',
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
      when(() => auth.onAuthStateChange).thenAnswer((_) => authController.stream);
      when(() => client.rpc('link_google_player_account')).thenAnswer(
        (_) => _FakeRpcBuilder(),
      );
      when(() => client.from(any())).thenThrow(Exception('Offline'));

      final repo = SupabaseAuthRepository(client: client);
      addTearDown(repo.dispose);

      final emitted = <AppUser?>[];
      final sub = repo.authStateChanges().listen(emitted.add);
      addTearDown(sub.cancel);

      // tokenRefreshed after initialSession should not re-run link_google_player_account.
      authController.add(AuthState(AuthChangeEvent.tokenRefreshed, session));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      verify(() => client.rpc('link_google_player_account')).called(1);
      expect(emitted.isNotEmpty, isTrue);
    });

    test('restores expired session via refreshSession and preserves user', () async {
      final client = _MockSupabaseClient();
      final auth = _MockGoTrueClient();
      final user = User(
        id: 'u-refresh',
        appMetadata: const {'role': 'player', 'is_active': true},
        userMetadata: const {'full_name': 'Refreshed'},
        aud: 'authenticated',
        email: 'refresh@beyond11.com',
        createdAt: '2026-01-01T00:00:00Z',
      );
      // exp: 1 -> expired in 1970
      final expiredSession = Session(
        accessToken: 'eyJhbGciOiJIUzI1NiJ9.eyJleHAiOjF9.sig',
        tokenType: 'bearer',
        expiresIn: 0,
        refreshToken: 'refresh-tok',
        user: user,
      );
      final freshSession = Session(
        accessToken: 'eyJhbGciOiJIUzI1NiJ9.eyJleHAiOjk5OTk5OTk5OTl9.sig',
        tokenType: 'bearer',
        expiresIn: 3600,
        refreshToken: 'refresh-tok-2',
        user: user,
      );

      when(() => client.auth).thenReturn(auth);
      when(() => auth.currentSession).thenReturn(expiredSession);
      when(() => auth.refreshSession()).thenAnswer(
        (_) async => AuthResponse(session: freshSession, user: user),
      );
      when(() => auth.onAuthStateChange).thenAnswer((_) => const Stream.empty());
      when(() => client.rpc('link_google_player_account')).thenAnswer(
        (_) => _FakeRpcBuilder(),
      );
      when(() => client.from(any())).thenThrow(Exception('Offline'));

      final repo = SupabaseAuthRepository(client: client);
      addTearDown(repo.dispose);
      final emitted = await repo.authStateChanges().toList();

      verify(() => auth.refreshSession()).called(1);
      expect(emitted.single?.uid, 'u-refresh');
    });

    test('authErrorProvider preserves error across signedOut and clears on dismissal or new user', () async {
      final client = _MockSupabaseClient();
      final auth = _MockGoTrueClient();
      final authController = StreamController<AuthState>();
      addTearDown(authController.close);

      final deniedUser = User(
        id: 'u-denied-2',
        appMetadata: const {'role': 'player'},
        userMetadata: const {},
        aud: 'authenticated',
        email: 'nope@example.com',
        createdAt: '2026-01-01T00:00:00Z',
      );
      final deniedSession = Session(
        accessToken: 'eyJhbGciOiJIUzI1NiJ9.eyJleHAiOjk5OTk5OTk5OTl9.sig',
        tokenType: 'bearer',
        expiresIn: 3600,
        refreshToken: 'refresh-tok',
        user: deniedUser,
      );

      when(() => client.auth).thenReturn(auth);
      when(() => auth.currentSession).thenReturn(null);
      when(() => auth.onAuthStateChange).thenAnswer((_) => authController.stream);
      when(() => auth.signOut()).thenAnswer((_) async {});
      when(() => client.rpc('link_google_player_account')).thenThrow(
        const PostgrestException(
          message: 'Access denied: nope@example.com is not registered in BEYOND 11.',
        ),
      );

      final repo = SupabaseAuthRepository(client: client);
      final container = ProviderContainer(
        overrides: [
          supabaseReadyProvider.overrideWithValue(true),
          authRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(() {
        repo.dispose();
        container.dispose();
      });

      // Keep providers active.
      container.listen(authStateProvider, (_, _) {});
      container.listen(authErrorProvider, (_, _) {});

      authController.add(AuthState(AuthChangeEvent.signedIn, deniedSession));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(
        container.read(authErrorProvider),
        'This Google account is not authorized for BEYOND 11. Please contact the Super Admin.',
      );

      // A subsequent signedOut event must NOT clear the persistent error.
      authController.add(const AuthState(AuthChangeEvent.signedOut, null));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(
        container.read(authErrorProvider),
        'This Google account is not authorized for BEYOND 11. Please contact the Super Admin.',
      );

      // Explicit dismissal clears it.
      container.read(authErrorProvider.notifier).clear();
      expect(container.read(authErrorProvider), isNull);
    });

    test('inactive account denial signs out and emits inactive message without offline fallback', () async {
      final client = _MockSupabaseClient();
      final auth = _MockGoTrueClient();
      final user = User(
        id: 'u-inactive',
        appMetadata: const {'role': 'player'},
        userMetadata: const {'full_name': 'Inactive'},
        aud: 'authenticated',
        email: 'inactive@beyond11.com',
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
      when(() => client.rpc('link_google_player_account')).thenAnswer(
        (_) => _FakeRpcBuilder(),
      );
      when(() => client.from(any())).thenAnswer(
        (_) => _FakeSupabaseQueryBuilder(
          singleRow: const {
            'id': 'u-inactive',
            'email': 'inactive@beyond11.com',
            'display_name': 'Inactive',
            'is_active': false,
          },
        ),
      );

      final repo = SupabaseAuthRepository(client: client);
      addTearDown(repo.dispose);
      final errors = <String>[];
      final errSub = repo.authErrorStream.listen(errors.add);
      addTearDown(errSub.cancel);

      final emitted = await repo.authStateChanges().toList();
      expect(emitted, [null]);
      expect(errors, [
        'This player account is currently inactive. Please contact the Super Admin.',
      ]);
      verify(() => auth.signOut()).called(1);
    });

    test('coalesces multiple concurrent reverifyAccountStatus requests into one resolution', () async {
      final client = _MockSupabaseClient();
      final auth = _MockGoTrueClient();
      final authController = StreamController<AuthState>();
      addTearDown(authController.close);

      final user = User(
        id: 'u-multi',
        appMetadata: const {'role': 'player', 'jersey_number': 5},
        userMetadata: const {'full_name': 'Multi'},
        aud: 'authenticated',
        email: 'multi@beyond11.com',
        createdAt: '2026-01-01T00:00:00Z',
      );
      final session = Session(
        accessToken: 'eyJhbGciOiJIUzI1NiJ9.eyJleHAiOjk5OTk5OTk5OTl9.sig',
        tokenType: 'bearer',
        expiresIn: 3600,
        refreshToken: 'refresh-tok',
        user: user,
      );

      var rpcCount = 0;
      when(() => client.auth).thenReturn(auth);
      when(() => auth.currentSession).thenReturn(session);
      when(() => auth.onAuthStateChange).thenAnswer((_) => authController.stream);
      when(() => client.rpc('link_google_player_account')).thenAnswer((_) {
        rpcCount++;
        if (rpcCount == 1) {
          throw Exception('Offline');
        }
        return _FakeRpcBuilder();
      });
      when(() => client.from(any())).thenAnswer(
        (_) => _FakeSupabaseQueryBuilder(
          singleRow: const {
            'id': 'u-multi',
            'email': 'multi@beyond11.com',
            'display_name': 'Multi',
            'is_active': true,
          },
        ),
      );

      final repo = SupabaseAuthRepository(client: client);
      addTearDown(repo.dispose);
      final emitted = <AppUser?>[];
      final sub = repo.authStateChanges().listen(emitted.add);
      addTearDown(sub.cancel);

      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(emitted.last?.isAccountStatusVerified, isFalse);

      // Fire two concurrent retry requests.
      final results = await Future.wait([
        repo.reverifyAccountStatus(),
        repo.reverifyAccountStatus(),
      ]);

      expect(rpcCount, 2);
      expect(results[0]?.isAccountStatusVerified, isTrue);
      expect(results[1]?.isAccountStatusVerified, isTrue);
    });

    test('auth event arriving during retry supersedes stale retry result', () async {
      final client = _MockSupabaseClient();
      final auth = _MockGoTrueClient();
      final authController = StreamController<AuthState>();
      addTearDown(authController.close);

      final user = User(
        id: 'u-race',
        appMetadata: const {'role': 'player'},
        userMetadata: const {'full_name': 'Race'},
        aud: 'authenticated',
        email: 'race@beyond11.com',
        createdAt: '2026-01-01T00:00:00Z',
      );
      final session = Session(
        accessToken: 'eyJhbGciOiJIUzI1NiJ9.eyJleHAiOjk5OTk5OTk5OTl9.sig',
        tokenType: 'bearer',
        expiresIn: 3600,
        refreshToken: 'refresh-tok',
        user: user,
      );

      var attempt = 0;
      final slowRpc = Completer<dynamic>();
      when(() => client.auth).thenReturn(auth);
      when(() => auth.currentSession).thenReturn(session);
      when(() => auth.onAuthStateChange).thenAnswer((_) => authController.stream);
      when(() => client.rpc('link_google_player_account')).thenAnswer((_) {
        attempt++;
        if (attempt == 1) {
          throw Exception('Offline');
        }
        return _DelayedRpcBuilder(slowRpc.future);
      });

      final repo = SupabaseAuthRepository(client: client);
      addTearDown(repo.dispose);
      final emitted = <AppUser?>[];
      final sub = repo.authStateChanges().listen(emitted.add);
      addTearDown(sub.cancel);

      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(emitted.last?.isAccountStatusVerified, isFalse);

      // Start retry, then immediately emit signedOut while RPC is in flight.
      final retryFuture = repo.reverifyAccountStatus();
      await Future<void>.delayed(Duration.zero);
      authController.add(const AuthState(AuthChangeEvent.signedOut, null));
      await Future<void>.delayed(Duration.zero);

      slowRpc.complete(null);
      final retryResult = await retryFuture;
      await Future<void>.delayed(Duration.zero);

      expect(retryResult, isNull);
      expect(emitted.last, isNull);
    });

    test('stream cancellation and repository disposal resolve pending retry completers safely', () async {
      final client = _MockSupabaseClient();
      final auth = _MockGoTrueClient();
      final authController = StreamController<AuthState>();
      addTearDown(authController.close);

      final user = User(
        id: 'u-dispose',
        appMetadata: const {'role': 'player'},
        userMetadata: const {'full_name': 'Dispose'},
        aud: 'authenticated',
        email: 'dispose@beyond11.com',
        createdAt: '2026-01-01T00:00:00Z',
      );
      final session = Session(
        accessToken: 'eyJhbGciOiJIUzI1NiJ9.eyJleHAiOjk5OTk5OTk5OTl9.sig',
        tokenType: 'bearer',
        expiresIn: 3600,
        refreshToken: 'refresh-tok',
        user: user,
      );

      final neverCompletingRpc = Completer<dynamic>();
      var attempt = 0;
      when(() => client.auth).thenReturn(auth);
      when(() => auth.currentSession).thenReturn(session);
      when(() => auth.onAuthStateChange).thenAnswer((_) => authController.stream);
      when(() => client.rpc('link_google_player_account')).thenAnswer((_) {
        attempt++;
        if (attempt == 1) {
          throw Exception('Offline');
        }
        return _DelayedRpcBuilder(neverCompletingRpc.future);
      });

      final repo = SupabaseAuthRepository(client: client);
      final sub = repo.authStateChanges().listen((_) {});
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final retryFuture = repo.reverifyAccountStatus();
      await Future<void>.delayed(Duration.zero);

      // Cancel stream and dispose repository while RPC is still pending.
      await sub.cancel();
      repo.dispose();

      final result = await retryFuture.timeout(const Duration(seconds: 2));
      expect(result, isNull);
    });
  });

  group('Notification deep-link protection', () {
    const verifiedPlayer = AppUser(
      uid: 'p1',
      email: 'p1@beyond11.com',
      displayName: 'Player',
      role: UserRole.player,
      isAccountStatusVerified: true,
    );
    const verifiedAdmin = AppUser(
      uid: 'ak',
      email: 'ak@beyond11.com',
      displayName: 'AK',
      role: UserRole.superAdmin,
      isAccountStatusVerified: true,
    );

    test('blocks unauthenticated and unverified users from notification navigation', () {
      expect(
        canHandleNotificationTap(
          user: null,
          isMockMode: false,
          destination: NotificationDestination.matchDetail,
        ),
        isFalse,
      );
      expect(
        canHandleNotificationTap(
          user: verifiedPlayer.copyWith(isAccountStatusVerified: false),
          isMockMode: false,
          destination: NotificationDestination.matchDetail,
        ),
        isFalse,
      );
      expect(
        canHandleNotificationTap(
          user: verifiedAdmin.copyWith(isAccountStatusVerified: false),
          isMockMode: false,
          destination: NotificationDestination.adminProfileRequests,
        ),
        isFalse,
      );
    });

    test('enforces role separation and preserves mock mode for notification navigation', () {
      expect(
        canHandleNotificationTap(
          user: verifiedPlayer,
          isMockMode: false,
          destination: NotificationDestination.adminProfileRequests,
        ),
        isFalse,
      );
      expect(
        canHandleNotificationTap(
          user: verifiedAdmin,
          isMockMode: false,
          destination: NotificationDestination.adminProfileRequests,
        ),
        isTrue,
      );
      expect(
        canHandleNotificationTap(
          user: verifiedPlayer.copyWith(isAccountStatusVerified: false),
          isMockMode: true,
          destination: NotificationDestination.matchDetail,
        ),
        isTrue,
      );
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
