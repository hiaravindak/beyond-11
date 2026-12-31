import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/config/supabase_env_config.dart';
import '../../../../core/mock/mock_repositories.dart';
import '../../../../core/notifications/push_notification_service.dart';
import '../../data/auth_repository.dart';
import '../../domain/app_user.dart';
import '../../domain/user_role.dart';

/// Tracks whether Supabase was initialized with build-time configuration.
final supabaseReadyProvider = Provider<bool>((ref) {
  if (!SupabaseEnvConfig.isConfigured) return false;
  try {
    Supabase.instance.client;
    return true;
  } catch (_) {
    return false;
  }
});

/// Active when Supabase is not configured, enabling the local 14-player mock experience.
final isMockModeProvider = Provider<bool>((ref) {
  return !ref.watch(supabaseReadyProvider);
});

/// Provides the active [AuthRepository].
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final isReady = ref.watch(supabaseReadyProvider);
  if (!isReady) {
    return MockAuthRepository(ref.watch(mockClubStoreProvider));
  }
  final repo = SupabaseAuthRepository(client: Supabase.instance.client);
  ref.onDispose(repo.dispose);
  return repo;
});

/// Streams the current authenticated [AppUser] (or null if signed out).
final authStateProvider = StreamProvider<AppUser?>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges();
});

/// Dedicated persistent authentication error state.
///
/// Preserves error messages across `signOut()` / `signedOut` events until
/// explicitly dismissed, a new sign-in attempt starts, or a valid user session
/// is established.
class AuthErrorNotifier extends Notifier<String?> {
  @override
  String? build() {
    final repo = ref.watch(authRepositoryProvider);
    if (repo is SupabaseAuthRepository) {
      final sub = repo.authErrorStream.listen((message) {
        state = message;
      });
      ref.onDispose(sub.cancel);
    }
    ref.listen<AsyncValue<AppUser?>>(authStateProvider, (_, next) {
      final user = next.value;
      final isMock = ref.read(isMockModeProvider);
      if (user != null && (isMock || user.isAccountStatusVerified)) {
        state = null;
      }
    });
    return null;
  }

  void setError(String message) {
    final trimmed = message.trim();
    if (trimmed.isNotEmpty) {
      state = trimmed;
    }
  }

  void clear() {
    state = null;
  }
}

final authErrorProvider =
    NotifierProvider<AuthErrorNotifier, String?>(AuthErrorNotifier.new);

/// Handles sign-in, password updates, and sign-out UI state.
class AuthController extends AsyncNotifier<void> {
  bool _googleSignInInFlight = false;
  bool _verificationInFlight = false;

  @override
  Future<void> build() async {}

  void clearError() {
    if (state.hasError) {
      state = const AsyncData<void>(null);
    }
  }

  Future<bool> signInWithGoogle() async {
    if (_googleSignInInFlight) {
      return false;
    }
    _googleSignInInFlight = true;
    ref.read(authErrorProvider.notifier).clear();
    state = const AsyncLoading();
    try {
      state = await AsyncValue.guard(() async {
        await ref.read(authRepositoryProvider).signInWithGoogle();
      });
      if (state.hasError) {
        ref
            .read(authErrorProvider.notifier)
            .setError(state.error.toString());
        return false;
      }
      return true;
    } finally {
      _googleSignInInFlight = false;
    }
  }

  Future<bool> signInWithPlayer({
    required String playerId,
    required String password,
  }) async {
    ref.read(authErrorProvider.notifier).clear();
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(authRepositoryProvider);
      if (repo is MockAuthRepository) {
        await repo.signInWithPlayer(playerId: playerId, password: password);
      } else {
        throw const AuthFailure(
          'Player password login is available in local/mock mode. Use Google Sign-In when Supabase is connected.',
        );
      }
    });
    if (state.hasError) {
      ref.read(authErrorProvider.notifier).setError(state.error.toString());
    }
    return !state.hasError;
  }

  Future<bool> retryVerification() async {
    if (_verificationInFlight) return false;
    _verificationInFlight = true;
    ref.read(authErrorProvider.notifier).clear();
    state = const AsyncLoading();
    try {
      state = await AsyncValue.guard(() async {
        final repo = ref.read(authRepositoryProvider);
        final AppUser? user;
        if (repo is SupabaseAuthRepository) {
          user = await repo.reverifyAccountStatus();
        } else {
          ref.invalidate(authStateProvider);
          user = await ref.read(authStateProvider.future);
        }
        if (user != null && !user.isAccountStatusVerified) {
          throw const AuthFailure(
            'Still unable to verify your account with the server. Please check your internet connection and try again.',
          );
        }
      });
      if (state.hasError) {
        ref.read(authErrorProvider.notifier).setError(state.error.toString());
        return false;
      }
      return true;
    } finally {
      _verificationInFlight = false;
    }
  }

  Future<bool> changePassword({
    required String playerId,
    required String currentPassword,
    required String newPassword,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(authRepositoryProvider);
      if (repo is MockAuthRepository) {
        await repo.changePassword(
          playerId: playerId,
          currentPassword: currentPassword,
          newPassword: newPassword,
        );
      } else {
        throw const AuthFailure(
          'Password updates will be enabled with Supabase Auth.',
        );
      }
    });
    return !state.hasError;
  }

  Future<void> signOut() async {
    ref.read(authErrorProvider.notifier).clear();
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final uid = ref.read(authStateProvider).value?.uid;
      if (uid != null && ref.read(supabaseReadyProvider)) {
        try {
          await ref.read(fcmClientServiceProvider).unlinkForUser(uid);
        } catch (_) {
          // Never block signOut if FCM unlink or Supabase client is unavailable.
        }
      }
      await ref.read(authRepositoryProvider).signOut();
    });
  }
}

final authControllerProvider =
    AsyncNotifierProvider<AuthController, void>(AuthController.new);

/// Provides the active [SupabaseClient] instance.
final supabaseClientProvider = Provider<SupabaseClient>((ref) {
  return Supabase.instance.client;
});

/// Returns true when the signed-in user is the Super Admin (AK #33).
final isSuperAdminProvider = Provider<bool>((ref) {
  return ref.watch(authStateProvider).value?.role == UserRole.superAdmin;
});
