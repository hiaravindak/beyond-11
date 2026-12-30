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
  return SupabaseAuthRepository(client: Supabase.instance.client);
});

/// Streams the current authenticated [AppUser] (or null if signed out).
final authStateProvider = StreamProvider<AppUser?>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges();
});

/// Handles sign-in, password updates, and sign-out UI state.
class AuthController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<bool> signInWithGoogle() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(authRepositoryProvider).signInWithGoogle();
    });
    return !state.hasError;
  }

  Future<bool> signInWithPlayer({
    required String playerId,
    required String password,
  }) async {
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
    return !state.hasError;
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
