import 'dart:async';

import 'package:flutter/foundation.dart';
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
  Future<Session?>? _refreshInFlight;
  final Set<String> _verifiedUserIdsInSession = <String>{};

  @override
  Stream<AppUser?> authStateChanges() async* {
    // Emit the persisted session immediately so startup routing does not
    // stall or miss an already-restored session, then track auth events.
    yield await _resolveSession(
      client.auth.currentSession,
      event: AuthChangeEvent.initialSession,
    );
    await for (final authState in client.auth.onAuthStateChange) {
      if (authState.event == AuthChangeEvent.initialSession) {
        // Already resolved above from client.auth.currentSession.
        continue;
      }
      if (authState.event == AuthChangeEvent.signedOut) {
        _verifiedUserIdsInSession.clear();
        debugPrint('[B11_AUTH] event=signedOut');
        yield null;
        continue;
      }
      yield await _resolveSession(authState.session, event: authState.event);
    }
  }

  Future<Session?> _refreshSessionSafely() {
    final existing = _refreshInFlight;
    if (existing != null) return existing;

    final future = () async {
      try {
        final refreshed = await client.auth.refreshSession();
        return refreshed.session ?? client.auth.currentSession;
      } finally {
        _refreshInFlight = null;
      }
    }();
    _refreshInFlight = future;
    return future;
  }

  static bool _isUnrecoverableRefreshError(AuthException e) {
    final msg = e.message.toLowerCase();
    final code = (e.code ?? '').toLowerCase();
    return code == 'refresh_token_not_found' ||
        code == 'invalid_grant' ||
        msg.contains('refresh_token_not_found') ||
        msg.contains('invalid refresh token') ||
        msg.contains('refresh token not found');
  }

  static String mapAccountDenialMessage(String rawMessage) {
    final msg = rawMessage.toLowerCase();
    if (msg.contains('not registered in beyond 11')) {
      return 'This Google account is not authorized for BEYOND 11. Please contact the Super Admin.';
    }
    if (msg.contains('does not match') || msg.contains('mismatch')) {
      return 'The signed-in Google email does not match the email authorized for this player.';
    }
    if (msg.contains('verified google email is required')) {
      return 'Please verify your Google email address before continuing.';
    }
    if (msg.contains('currently inactive') ||
        msg.contains('disabled by super admin')) {
      return 'This player account is currently inactive. Please contact the Super Admin.';
    }
    if (msg.contains('already linked to another account')) {
      return 'This player account is already linked to another account.';
    }
    if (msg.contains('socketexception') ||
        msg.contains('failed host lookup') ||
        msg.contains('network') ||
        msg.contains('timed out')) {
      return 'Unable to connect. Please check your internet connection and try again.';
    }
    return 'Something went wrong. Please try again.';
  }

  static bool _isExplicitAccountDenial(PostgrestException e) {
    final msg = e.message.toLowerCase();
    return msg.contains('not registered in beyond 11') ||
        msg.contains('does not match') ||
        msg.contains('mismatch') ||
        msg.contains('disabled by super admin') ||
        msg.contains('currently inactive') ||
        msg.contains('already linked to another account') ||
        msg.contains('verified google email is required');
  }

  Future<AppUser?> _resolveSession(
    Session? session, {
    required AuthChangeEvent event,
  }) async {
    var activeSession = session;
    if (activeSession == null) {
      debugPrint('[B11_AUTH] event=${event.name} hasSession=false');
      return null;
    }

    debugPrint(
      '[B11_AUTH] event=${event.name} hasSession=true isExpired=${activeSession.isExpired}',
    );

    // Refresh expired access tokens using the persisted refresh token before
    // making any authenticated RPC calls. Guarded by _refreshInFlight so
    // concurrent auth events never race on refresh token rotation.
    if (activeSession.isExpired) {
      try {
        activeSession = await _refreshSessionSafely();
        if (activeSession == null) {
          debugPrint('[B11_AUTH] refresh returned null session');
          return null;
        }
        debugPrint('[B11_AUTH] session refreshed successfully');
      } on AuthException catch (e) {
        if (_isUnrecoverableRefreshError(e)) {
          debugPrint(
            '[B11_AUTH] unrecoverable refresh error (${e.code ?? e.runtimeType}); signing out',
          );
          await client.auth.signOut();
          return null;
        }
        debugPrint(
          '[B11_AUTH] transient AuthException during refresh (${e.code ?? e.runtimeType}); keeping cached session',
        );
      } catch (e) {
        debugPrint(
          '[B11_AUTH] offline/network error during refresh (${e.runtimeType}); keeping cached session',
        );
      }
    }

    final user = activeSession?.user;
    if (user == null) return null;

    // Strictly enforce server-managed app_metadata; never trust user_metadata for roles.
    final appMeta = user.appMetadata;
    final userMeta = user.userMetadata ?? const <String, dynamic>{};
    final role = UserRole.fromClaim(appMeta['role']);

    if (!_verifiedUserIdsInSession.contains(user.id) ||
        event == AuthChangeEvent.signedIn) {
      try {
        await client.rpc('link_google_player_account');
        _verifiedUserIdsInSession.add(user.id);
      } on PostgrestException catch (e) {
        if (_isExplicitAccountDenial(e)) {
          debugPrint('[B11_AUTH] account denied by server policy; signing out');
          _verifiedUserIdsInSession.remove(user.id);
          await client.auth.signOut();
          throw AuthFailure(mapAccountDenialMessage(e.message));
        }

        final msg = e.message.toLowerCase();
        final isJwtIssue = e.code == 'PGRST301' ||
            e.code == 'PGRST303' ||
            msg.contains('jwt') ||
            msg.contains('authentication required');
        if (isJwtIssue) {
          try {
            await _refreshSessionSafely();
            await client.rpc('link_google_player_account');
            _verifiedUserIdsInSession.add(user.id);
          } catch (_) {
            debugPrint(
              '[B11_AUTH] link RPC retry failed; using cached session',
            );
            return _cachedAppUser(user, role, appMeta, userMeta);
          }
        } else {
          debugPrint(
            '[B11_AUTH] transient PostgrestException (${e.code}); using cached session',
          );
          return _cachedAppUser(user, role, appMeta, userMeta);
        }
      } catch (e) {
        // Transient offline/network error on startup: keep the persisted local
        // session active using verified JWT metadata instead of forcing re-login.
        debugPrint(
          '[B11_AUTH] network error during link RPC (${e.runtimeType}); using cached session',
        );
        return _cachedAppUser(user, role, appMeta, userMeta);
      }
    }

    Map<String, dynamic>? userRow;
    try {
      userRow = await client
          .from(AppConstants.usersCollection)
          .select()
          .eq('id', user.uidOrId)
          .maybeSingle();
    } catch (_) {
      // Fallback to cached JWT metadata if profile row fetch fails offline.
      userRow = null;
    }

    final isActive = (userRow?['is_active'] as bool?) ??
        (appMeta['is_active'] as bool?) ??
        true;
    if (!isActive) {
      await client.auth.signOut();
      throw const AuthFailure(
        'This player account is currently inactive. Please contact the Super Admin.',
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

  Future<AppUser> _cachedAppUser(
    User user,
    UserRole role,
    Map<String, dynamic> appMeta,
    Map<String, dynamic> userMeta,
  ) async {
    final cachedActive = (appMeta['is_active'] as bool?) ?? true;
    if (!cachedActive) {
      await client.auth.signOut();
      throw const AuthFailure(
        'This player account is currently inactive. Please contact the Super Admin.',
      );
    }
    final cachedName = (userMeta['full_name'] as String?) ??
        (userMeta['name'] as String?) ??
        user.email ??
        (role.isSuperAdmin ? AppConstants.superAdminName : 'Player');
    return AppUser(
      uid: user.id,
      email: user.email ?? '',
      phoneNumber: user.phone,
      displayName: cachedName,
      role: role,
      jerseyNumber: (appMeta['jersey_number'] as num?)?.toInt(),
      isActive: cachedActive,
      photoUrl: (userMeta['avatar_url'] as String?) ??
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
