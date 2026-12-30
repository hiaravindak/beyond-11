import 'package:beyond_11/core/router/app_router.dart';
import 'package:beyond_11/features/auth/domain/app_user.dart';
import 'package:beyond_11/features/auth/domain/user_role.dart';
import 'package:beyond_11/features/auth/presentation/screens/login_screen.dart';
import 'package:flutter_test/flutter_test.dart';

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
  });
}
