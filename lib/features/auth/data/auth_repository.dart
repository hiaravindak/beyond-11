import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_env_config.dart';
import '../../../core/constants/app_constants.dart';
import '../domain/app_user.dart';
import '../domain/user_role.dart';

/// Exception thrown for user-facing authentication failures.
class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Contract for BEYOND 11 authentication operations.
abstract interface class AuthRepository {
  Stream<AppUser?> authStateChanges();
  Future<bool> signInWithGoogle();
  Future<void> signOut();
}

/// Supabase-backed [AuthRepository] using Google OAuth (PKCE),
/// server-side `link_google_player_account()` allowlist enforcement,
/// and `app_metadata` claims for Super Admin AK.
class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository({required this.client});

  final SupabaseClient client;

  @override
  Stream<AppUser?> authStateChanges() async* {
    yield await _resolveSession(client.auth.currentSession);
    yield* client.auth.onAuthStateChange.asyncMap((authState) {
      return _resolveSession(authState.session);
    });
  }

  Future<AppUser?> _resolveSession(Session? session) async {
    final user = session?.user;
    if (user == null) return null;

    // Strictly enforce server-managed app_metadata; never trust user_metadata for roles.
    final appMeta = user.appMetadata;
    final userMeta = user.userMetadata ?? const <String, dynamic>{};
    final role = UserRole.fromClaim(appMeta['role']);

    try {
      await client.rpc('link_google_player_account');
    } on PostgrestException catch (e) {
      await client.auth.signOut();
      throw AuthFailure(
        e.message.isNotEmpty
            ? e.message
            : 'Your Google account is not authorized for BEYOND 11.',
      );
    }

    final userRow = await client
        .from(AppConstants.usersCollection)
        .select()
        .eq('id', user.uidOrId)
        .maybeSingle();

    final isActive = (userRow?['is_active'] as bool?) ??
        (appMeta['is_active'] as bool?) ??
        true;
    if (!isActive) {
      await client.auth.signOut();
      throw const AuthFailure(
        'Your account is currently disabled. Contact Super Admin AK.',
      );
    }

    final displayName = (userRow?['display_name'] as String?) ??
        (userMeta['full_name'] as String?) ??
        (userMeta['name'] as String?) ??
        user.email ??
        (role.isSuperAdmin ? AppConstants.superAdminName : 'Player');

    return AppUser(
      uid: user.id,
      email: (userRow?['email'] as String?) ?? user.email ?? '',
      phoneNumber: user.phone,
      displayName: displayName,
      role: role,
      jerseyNumber: (userRow?['jersey_number'] as num?)?.toInt() ??
          (appMeta['jersey_number'] as num?)?.toInt(),
      isActive: isActive,
      photoUrl: (userRow?['photo_url'] as String?) ??
          (userMeta['avatar_url'] as String?) ??
          (userMeta['picture'] as String?),
    );
  }

  @override
  Future<bool> signInWithGoogle() async {
    try {
      final launched = await client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: SupabaseEnvConfig.oauthRedirectUrl,
      );
      if (!launched) {
        throw const AuthFailure(
          'Unable to open Google Sign-In. Please try again.',
        );
      }
      return true;
    } on AuthException catch (e) {
      throw AuthFailure(
        e.message.isNotEmpty
            ? e.message
            : 'Google Sign-In failed. Please try again.',
      );
    } on AuthFailure {
      rethrow;
    } catch (_) {
      throw const AuthFailure(
        'Google Sign-In was cancelled or failed. Please try again.',
      );
    }
  }

  @override
  Future<void> signOut() => client.auth.signOut();
}

extension on User {
  String get uidOrId => id;
}

/// Fallback repository used when Supabase is not yet configured.
class UnconfiguredAuthRepository implements AuthRepository {
  @override
  Stream<AppUser?> authStateChanges() => Stream.value(null);

  @override
  Future<bool> signInWithGoogle() async {
    throw const AuthFailure(
      'Supabase is not configured. Launch with --dart-define-from-file=.env.json.',
    );
  }

  @override
  Future<void> signOut() async {}
}
