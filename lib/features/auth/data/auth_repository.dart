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
  final StreamController<String> _errorController =
      StreamController<String>.broadcast();
  Future<AppUser?> Function()? _activeReverifyHandler;
  Future<AppUser?>? _reverifyInFlight;
  final Set<Completer<AppUser?>> _pendingReverifyCompleters =
      <Completer<AppUser?>>{};
  Future<Session?>? _refreshInFlight;
  final Map<String, Future<void>> _linkingInFlight = <String, Future<void>>{};
  final Set<String> _verifiedUserIdsInSession = <String>{};
  bool _isInternalSignOut = false;

  /// Broadcast stream of user-facing authentication errors that persist across
  /// internal `signOut()` calls without terminating `authStateChanges()`.
  Stream<String> get authErrorStream => _errorController.stream;

  void dispose() {
    _activeReverifyHandler = null;
    for (final completer in _pendingReverifyCompleters.toList()) {
      if (!completer.isCompleted) {
        completer.complete(null);
      }
    }
    _pendingReverifyCompleters.clear();
    if (!_errorController.isClosed) {
      _errorController.close();
    }
  }

  /// Re-runs server-side session verification and emits the result onto the
  /// active `authStateChanges()` stream without tearing down subscriptions.
  Future<AppUser?> reverifyAccountStatus() {
    final existing = _reverifyInFlight;
    if (existing != null) return existing;

    final future = () async {
      try {
        final handler = _activeReverifyHandler;
        if (handler != null) {
          return await handler();
        }
        try {
          return await _resolveSession(
            client.auth.currentSession,
            event: AuthChangeEvent.initialSession,
          );
        } on AuthFailure catch (e) {
          _emitError(e.message);
          return null;
        } catch (e) {
          _emitError(mapAuthExceptionMessage(e));
          return null;
        }
      } finally {
        _reverifyInFlight = null;
      }
    }();
    _reverifyInFlight = future;
    return future;
  }

  void _emitError(String message) {
    if (!_errorController.isClosed && message.trim().isNotEmpty) {
      _errorController.add(message);
    }
  }

  @override
  Stream<AppUser?> authStateChanges() {
    late final StreamController<AppUser?> controller;
    StreamSubscription<AuthState>? authSub;
    var eventSerial = 0;
    Future<void> chain = Future<void>.value();
    final localCompleters = <Completer<AppUser?>>{};

    void completeLocal(Completer<AppUser?>? completer, AppUser? value) {
      if (completer != null) {
        localCompleters.remove(completer);
        _pendingReverifyCompleters.remove(completer);
        if (!completer.isCompleted) {
          completer.complete(value);
        }
      }
    }

    Future<void> handleResolution(
      Session? session, {
      required AuthChangeEvent event,
      required int serial,
      Completer<AppUser?>? completer,
    }) async {
      try {
        final resolved = await _resolveSession(session, event: event);
        final isCurrent = !controller.isClosed && serial == eventSerial;
        if (isCurrent) {
          controller.add(resolved);
          completeLocal(completer, resolved);
        } else {
          // Superseded by a newer auth event (e.g. signIn / signOut).
          completeLocal(completer, null);
        }
      } on AuthFailure catch (e) {
        _emitError(e.message);
        if (!controller.isClosed && serial == eventSerial) {
          controller.add(null);
        }
        completeLocal(completer, null);
      } catch (e) {
        debugPrint('[B11_AUTH] unexpected resolution error: ${e.runtimeType}');
        _emitError(mapAuthExceptionMessage(e));
        if (!controller.isClosed && serial == eventSerial) {
          controller.add(null);
        }
        completeLocal(completer, null);
      }
    }

    Future<AppUser?> triggerReverify() {
      if (controller.isClosed) {
        return Future<AppUser?>.value(null);
      }
      final completer = Completer<AppUser?>();
      localCompleters.add(completer);
      _pendingReverifyCompleters.add(completer);
      final serial = ++eventSerial;
      chain = chain.then(
        (_) => handleResolution(
          client.auth.currentSession,
          event: AuthChangeEvent.initialSession,
          serial: serial,
          completer: completer,
        ),
      );
      return completer.future;
    }

    void cleanupStream() {
      if (identical(_activeReverifyHandler, triggerReverify)) {
        _activeReverifyHandler = null;
      }
      for (final completer in localCompleters.toList()) {
        completeLocal(completer, null);
      }
    }

    controller = StreamController<AppUser?>(
      onListen: () {
        _activeReverifyHandler = triggerReverify;
        final initialSerial = ++eventSerial;
        chain = chain.then(
          (_) => handleResolution(
            client.auth.currentSession,
            event: AuthChangeEvent.initialSession,
            serial: initialSerial,
          ),
        );

        authSub = client.auth.onAuthStateChange.listen(
          (authState) {
            if (authState.event == AuthChangeEvent.initialSession) {
              // Already resolved above from client.auth.currentSession.
              return;
            }
            if (authState.event == AuthChangeEvent.signedOut) {
              _verifiedUserIdsInSession.clear();
              if (_isInternalSignOut) {
                debugPrint('[B11_AUTH] ignoring recursive internal signedOut');
                return;
              }
              debugPrint('[B11_AUTH] event=signedOut');
              final serial = ++eventSerial;
              chain = chain.then((_) async {
                if (!controller.isClosed && serial == eventSerial) {
                  controller.add(null);
                }
              });
              return;
            }

            final serial = ++eventSerial;
            chain = chain.then(
              (_) => handleResolution(
                authState.session,
                event: authState.event,
                serial: serial,
              ),
            );
          },
          onError: (Object error, StackTrace _) {
            debugPrint('[B11_AUTH] onAuthStateChange error: ${error.runtimeType}');
            _emitError(mapAuthExceptionMessage(error));
            final serial = ++eventSerial;
            if (!controller.isClosed && serial == eventSerial) {
              controller.add(null);
            }
          },
          onDone: () {
            chain.whenComplete(() {
              cleanupStream();
              if (!controller.isClosed) {
                controller.close();
              }
            });
          },
        );
      },
      onCancel: () async {
        cleanupStream();
        await authSub?.cancel();
        authSub = null;
      },
    );

    return controller.stream;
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

  static String mapAuthExceptionMessage(Object error) {
    if (error is AuthFailure) return error.message;
    if (error is PostgrestException) {
      return mapAccountDenialMessage(error.message);
    }
    if (error is AuthException) {
      final msg = error.message.toLowerCase();
      final code = (error.code ?? '').toLowerCase();
      if (code == 'access_denied' || msg.contains('access_denied')) {
        return 'Google Sign-In was cancelled or access was denied.';
      }
      if (msg.contains('cancel')) {
        return 'Google Sign-In was cancelled. Please try again.';
      }
      if (_isUnrecoverableRefreshError(error)) {
        return 'Your session expired. Please sign in with Google again.';
      }
      if (msg.contains('socketexception') ||
          msg.contains('failed host lookup') ||
          msg.contains('network') ||
          msg.contains('timed out')) {
        return 'Unable to connect. Please check your internet connection and try again.';
      }
      return 'Google Sign-In failed. Please try again.';
    }
    return mapAccountDenialMessage(error.toString());
  }

  Future<void> _signOutInternal() async {
    _isInternalSignOut = true;
    try {
      await client.auth.signOut();
    } finally {
      _isInternalSignOut = false;
    }
  }

  Future<void> _linkPlayerAccountOnce(String userId) {
    final existing = _linkingInFlight[userId];
    if (existing != null) return existing;

    late final Future<void> future;
    future = Future<void>(() async {
      try {
        await client.rpc('link_google_player_account');
        _verifiedUserIdsInSession.add(userId);
      } finally {
        if (identical(_linkingInFlight[userId], future)) {
          _linkingInFlight.remove(userId);
        }
      }
    });
    _linkingInFlight[userId] = future;
    return future;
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
          await _signOutInternal();
          throw const AuthFailure(
            'Your session expired. Please sign in with Google again.',
          );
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
        await _linkPlayerAccountOnce(user.id);
      } on PostgrestException catch (e) {
        if (_isExplicitAccountDenial(e)) {
          debugPrint('[B11_AUTH] account denied by server policy; signing out');
          _verifiedUserIdsInSession.remove(user.id);
          await _signOutInternal();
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
            await _linkPlayerAccountOnce(user.id);
          } on PostgrestException catch (retryErr) {
            if (_isExplicitAccountDenial(retryErr)) {
              _verifiedUserIdsInSession.remove(user.id);
              await _signOutInternal();
              throw AuthFailure(mapAccountDenialMessage(retryErr.message));
            }
            debugPrint(
              '[B11_AUTH] link RPC retry failed; using unverified offline session',
            );
            return _cachedAppUser(user, role, appMeta, userMeta);
          } catch (_) {
            debugPrint(
              '[B11_AUTH] link RPC retry failed; using unverified offline session',
            );
            return _cachedAppUser(user, role, appMeta, userMeta);
          }
        } else {
          debugPrint(
            '[B11_AUTH] transient PostgrestException (${e.code}); using unverified offline session',
          );
          return _cachedAppUser(user, role, appMeta, userMeta);
        }
      } catch (e) {
        // Transient offline/network error on startup: keep the persisted local
        // session active for offline UX, marked as unverified server-side.
        debugPrint(
          '[B11_AUTH] network error during link RPC (${e.runtimeType}); using unverified offline session',
        );
        return _cachedAppUser(user, role, appMeta, userMeta);
      }
    }

    Map<String, dynamic>? userRow;
    var userRowFetchSucceeded = false;
    try {
      userRow = await client
          .from(AppConstants.usersCollection)
          .select()
          .eq('id', user.uidOrId)
          .maybeSingle();
      userRowFetchSucceeded = true;
    } catch (_) {
      // Fallback to cached JWT metadata if profile row fetch fails offline.
      userRow = null;
    }

    final serverActive = userRow?['is_active'] as bool?;
    if (serverActive == false || appMeta['is_active'] == false) {
      await _signOutInternal();
      throw const AuthFailure(
        'This player account is currently inactive. Please contact the Super Admin.',
      );
    }

    final isAccountStatusVerified = userRowFetchSucceeded && serverActive == true;
    final isActive = serverActive ?? (appMeta['is_active'] as bool?) ?? true;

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
      isAccountStatusVerified: isAccountStatusVerified,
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
    if (appMeta['is_active'] == false) {
      await _signOutInternal();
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
      isActive: true,
      isAccountStatusVerified: false,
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
      throw AuthFailure(mapAuthExceptionMessage(e));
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
