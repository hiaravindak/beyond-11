import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/presentation/providers/auth_providers.dart';

/// Invokes the `send-push-notification` Edge Function with a single bounded
/// retry for transient errors when an `idempotency_key` is present, and logs
/// failures safely without throwing or blocking primary business operations.
Future<bool> invokePushNotificationSafely(
  SupabaseClient client, {
  required Map<String, dynamic> body,
  required String contextLabel,
  Duration retryDelay = const Duration(milliseconds: 400),
}) async {
  final hasIdempotencyKey =
      (body['idempotency_key'] as String?)?.trim().isNotEmpty ?? false;
  final maxAttempts = hasIdempotencyKey ? 2 : 1;

  for (var attempt = 1; attempt <= maxAttempts; attempt++) {
    try {
      await client.functions.invoke('send-push-notification', body: body);
      return true;
    } on FunctionException catch (e) {
      debugPrint(
        '[B11_PUSH] $contextLabel attempt $attempt/$maxAttempts failed '
        '(status=${e.status})',
      );
      // Do not retry 4xx client/authorization errors (e.g. 400, 401, 403).
      if (e.status >= 400 && e.status < 500) {
        return false;
      }
    } catch (e) {
      debugPrint(
        '[B11_PUSH] $contextLabel attempt $attempt/$maxAttempts failed '
        '(${e.runtimeType})',
      );
    }
    if (attempt < maxAttempts) {
      await Future<void>.delayed(retryDelay);
    }
  }
  return false;
}

enum PushNotificationEventType {
  matchScheduled('match_scheduled'),
  matchLive('match_live'),
  matchResult('match_result'),
  announcement('announcement'),
  profileReview('profile_review'),
  adminAlert('admin_alert'),
  deliveryBall('delivery_ball'),
  general('general');

  const PushNotificationEventType(this.wireName);
  final String wireName;

  static PushNotificationEventType fromString(String? value) {
    return PushNotificationEventType.values.firstWhere(
      (t) => t.wireName == value || t.name == value,
      orElse: () => PushNotificationEventType.general,
    );
  }

  /// Spam-prevention rule: never send device push notifications for every ball.
  bool get isEligibleForDevicePush => this != deliveryBall;
}

class NotificationPreferences {
  const NotificationPreferences({
    this.matchScheduled = true,
    this.matchLive = true,
    this.matchResult = true,
    this.announcements = true,
    this.profileUpdates = true,
  });

  final bool matchScheduled;
  final bool matchLive;
  final bool matchResult;
  final bool announcements;
  final bool profileUpdates;

  bool allows(PushNotificationEventType type) {
    if (!type.isEligibleForDevicePush) return false;
    return switch (type) {
      PushNotificationEventType.matchScheduled => matchScheduled,
      PushNotificationEventType.matchLive => matchLive,
      PushNotificationEventType.matchResult => matchResult,
      PushNotificationEventType.announcement => announcements,
      PushNotificationEventType.profileReview => profileUpdates,
      PushNotificationEventType.adminAlert => true,
      PushNotificationEventType.deliveryBall => false,
      PushNotificationEventType.general => true,
    };
  }

  NotificationPreferences copyWith({
    bool? matchScheduled,
    bool? matchLive,
    bool? matchResult,
    bool? announcements,
    bool? profileUpdates,
  }) {
    return NotificationPreferences(
      matchScheduled: matchScheduled ?? this.matchScheduled,
      matchLive: matchLive ?? this.matchLive,
      matchResult: matchResult ?? this.matchResult,
      announcements: announcements ?? this.announcements,
      profileUpdates: profileUpdates ?? this.profileUpdates,
    );
  }

  factory NotificationPreferences.fromSupabase(Map<String, dynamic>? row) {
    if (row == null) return const NotificationPreferences();
    return NotificationPreferences(
      matchScheduled: row['match_scheduled'] as bool? ?? true,
      matchLive: row['match_live'] as bool? ?? true,
      matchResult: row['match_result'] as bool? ?? true,
      announcements: row['announcements'] as bool? ?? true,
      profileUpdates: row['profile_updates'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toSupabase(String userId) => {
        'user_id': userId,
        'match_scheduled': matchScheduled,
        'match_live': matchLive,
        'match_result': matchResult,
        'announcements': announcements,
        'profile_updates': profileUpdates,
      };
}

/// Pure notification tap destination resolver for foreground, background,
/// and terminated-state notification launches.
enum NotificationDestination {
  matchDetail,
  matchScorecard,
  announcements,
  adminProfileRequests,
  profile,
  notificationsCenter,
}

({NotificationDestination destination, String? referenceId})
    resolveNotificationDestination({
  required String? type,
  required String? referenceId,
}) {
  final parsed = PushNotificationEventType.fromString(type);
  return switch (parsed) {
    PushNotificationEventType.matchScheduled ||
    PushNotificationEventType.matchLive =>
      (
        destination: referenceId != null
            ? NotificationDestination.matchDetail
            : NotificationDestination.notificationsCenter,
        referenceId: referenceId,
      ),
    PushNotificationEventType.matchResult => (
        destination: referenceId != null
            ? NotificationDestination.matchScorecard
            : NotificationDestination.notificationsCenter,
        referenceId: referenceId,
      ),
    PushNotificationEventType.announcement => (
        destination: NotificationDestination.announcements,
        referenceId: referenceId,
      ),
    PushNotificationEventType.profileReview => (
        destination: NotificationDestination.profile,
        referenceId: referenceId,
      ),
    PushNotificationEventType.adminAlert => (
        destination: NotificationDestination.adminProfileRequests,
        referenceId: referenceId,
      ),
    _ => (
        destination: NotificationDestination.notificationsCenter,
        referenceId: referenceId,
      ),
  };
}

abstract interface class PushNotificationRepository {
  Future<void> registerDeviceToken({
    required String userId,
    required String token,
    String platform = 'android',
    String provider = 'fcm',
  });

  Future<void> unlinkDeviceTokens({required String userId});

  Future<NotificationPreferences> fetchPreferences(String userId);
  Future<void> savePreferences(String userId, NotificationPreferences prefs);
}

class SupabasePushNotificationRepository implements PushNotificationRepository {
  SupabasePushNotificationRepository(this._client);
  final SupabaseClient _client;

  @override
  Future<void> registerDeviceToken({
    required String userId,
    required String token,
    String platform = 'android',
    String provider = 'fcm',
  }) async {
    try {
      await _client.rpc(
        'register_device_push_token',
        params: {
          'p_token': token,
          'p_platform': platform,
          'p_provider': provider,
        },
      );
      debugPrint(
        '[B11_FCM] register_device_push_token RPC succeeded (platform=$platform)',
      );
    } on PostgrestException catch (e) {
      debugPrint(
        '[B11_FCM] register_device_push_token RPC failed (code=${e.code}, message=${e.message})',
      );
      rethrow;
    } catch (e) {
      debugPrint(
        '[B11_FCM] register_device_push_token RPC error: ${e.runtimeType}',
      );
      rethrow;
    }
  }

  @override
  Future<void> unlinkDeviceTokens({required String userId}) async {
    await _client
        .from('device_push_tokens')
        .update({'is_active': false}).eq('user_id', userId);
  }

  @override
  Future<NotificationPreferences> fetchPreferences(String userId) async {
    final row = await _client
        .from('notification_preferences')
        .select()
        .eq('user_id', userId)
        .maybeSingle();
    return NotificationPreferences.fromSupabase(row);
  }

  @override
  Future<void> savePreferences(
    String userId,
    NotificationPreferences prefs,
  ) async {
    await _client
        .from('notification_preferences')
        .upsert(prefs.toSupabase(userId), onConflict: 'user_id');
  }
}

class MockPushNotificationRepository implements PushNotificationRepository {
  final Map<String, Set<String>> _tokensByUser = {};
  final Map<String, NotificationPreferences> _prefsByUser = {};

  @override
  Future<void> registerDeviceToken({
    required String userId,
    required String token,
    String platform = 'android',
    String provider = 'fcm',
  }) async {
    // Transfer physical token ownership: deactivate on any previous user.
    for (final entry in _tokensByUser.entries) {
      if (entry.key != userId) {
        entry.value.remove(token);
      }
    }
    _tokensByUser.putIfAbsent(userId, () => <String>{}).add(token);
  }

  @override
  Future<void> unlinkDeviceTokens({required String userId}) async {
    _tokensByUser.remove(userId);
  }

  @override
  Future<NotificationPreferences> fetchPreferences(String userId) async {
    return _prefsByUser[userId] ?? const NotificationPreferences();
  }

  @override
  Future<void> savePreferences(
    String userId,
    NotificationPreferences prefs,
  ) async {
    _prefsByUser[userId] = prefs;
  }

  Set<String> activeTokensFor(String userId) =>
      Set.unmodifiable(_tokensByUser[userId] ?? const <String>{});
}

/// Abstract adapter over FirebaseMessaging for clean unit testing without
/// requiring a live Firebase native channel.
abstract interface class FcmMessagingAdapter {
  Future<AuthorizationStatus> requestPermission();
  Future<String?> getToken();
  Stream<String> get onTokenRefresh;
  Stream<RemoteMessage> get onMessage;
  Stream<RemoteMessage> get onMessageOpenedApp;
  Future<RemoteMessage?> getInitialMessage();
}

class FirebaseMessagingAdapter implements FcmMessagingAdapter {
  FirebaseMessagingAdapter([FirebaseMessaging? instance])
      : _messaging = instance ?? FirebaseMessaging.instance;

  final FirebaseMessaging _messaging;

  @override
  Future<AuthorizationStatus> requestPermission() async {
    final settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    return settings.authorizationStatus;
  }

  @override
  Future<String?> getToken() async {
    try {
      await _messaging.register();
      debugPrint('[B11_FCM] FirebaseMessaging.register() completed');
    } on FirebaseException catch (e, st) {
      debugPrint(
        '[B11_FCM] FirebaseMessaging.register() failed: '
        'code=${e.code}, message=${e.message}, error=$e\n$st',
      );
      rethrow;
    } catch (e, st) {
      debugPrint(
        '[B11_FCM] FirebaseMessaging.register() failed: '
        'type=${e.runtimeType}, error=$e\n$st',
      );
      rethrow;
    }
    return null;
  }

  @override
  Stream<String> get onTokenRefresh => _messaging.onRegistered;

  @override
  Stream<RemoteMessage> get onMessage => FirebaseMessaging.onMessage;

  @override
  Stream<RemoteMessage> get onMessageOpenedApp =>
      FirebaseMessaging.onMessageOpenedApp;

  @override
  Future<RemoteMessage?> getInitialMessage() => _messaging.getInitialMessage();
}

typedef NotificationTapDestination = ({
  NotificationDestination destination,
  String? referenceId,
});

/// Coordinates Android 13+ / iOS FCM permissions, token registration, token
/// refresh, foreground/background/terminated message handling, deduplication,
/// and account-switch / logout token cleanup.
class FcmClientService {
  FcmClientService({
    required this.repository,
    FcmMessagingAdapter? messaging,
    String? platform,
  })  : _messaging = messaging ?? FirebaseMessagingAdapter(),
        _platform = platform ??
            (defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android');

  final PushNotificationRepository repository;
  final FcmMessagingAdapter _messaging;
  final String _platform;

  String? _activeUserId;
  bool _isInitializing = false;
  bool _isUnlinking = false;
  bool _hasRegisteredToken = false;
  AuthorizationStatus? _lastPermissionStatus;
  final Set<String> _unlinkedUsers = <String>{};
  final Set<String> _seenMessageIds = <String>{};

  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _openedAppSub;

  String? get activeUserId => _activeUserId;
  AuthorizationStatus? get lastPermissionStatus => _lastPermissionStatus;

  static const MethodChannel _settingsChannel =
      MethodChannel('com.beyond11.beyond_11/updater');

  static Future<void> openNotificationSettings() async {
    try {
      await _settingsChannel.invokeMethod<bool>('openNotificationSettings');
    } catch (_) {}
  }

  Future<void> initializeForUser(
    String userId, {
    void Function(RemoteMessage message)? onForegroundMessage,
    void Function(NotificationTapDestination tap)? onNotificationTap,
  }) async {
    if (_isInitializing) return;
    if (_activeUserId == userId && _hasRegisteredToken) return;
    _isInitializing = true;
    debugPrint('[B11_FCM] initializeForUser started (platform=$_platform)');

    try {
      await _disposeSubscriptions();
      if (_activeUserId != userId) {
        _hasRegisteredToken = false;
      }
      _activeUserId = userId;
      _unlinkedUsers.remove(userId);

      final authStatus = await _messaging.requestPermission();
      _lastPermissionStatus = authStatus;
      debugPrint('[B11_FCM] notification permission status: ${authStatus.name}');
      if (authStatus == AuthorizationStatus.denied) {
        return;
      }

      _tokenRefreshSub = _messaging.onTokenRefresh.listen((newToken) async {
        final uid = _activeUserId;
        debugPrint(
          '[B11_FCM] onTokenRefresh/onRegistered emitted (nonEmpty=${newToken.isNotEmpty}, hasActiveUser=${uid != null})',
        );
        if (uid != null && newToken.isNotEmpty) {
          try {
            await repository.registerDeviceToken(
              userId: uid,
              token: newToken,
              platform: _platform,
              provider: 'fcm',
            );
            _hasRegisteredToken = true;
          } catch (e) {
            debugPrint(
              '[B11_FCM] token refresh registration failed: ${e.runtimeType}',
            );
          }
        }
      });

      final token = await _messaging.getToken();
      debugPrint(
        '[B11_FCM] getToken() returned (nonEmpty=${token != null && token.isNotEmpty})',
      );
      if (token != null && token.isNotEmpty && _activeUserId == userId) {
        await repository.registerDeviceToken(
          userId: userId,
          token: token,
          platform: _platform,
          provider: 'fcm',
        );
        _hasRegisteredToken = true;
      }

      _foregroundSub = _messaging.onMessage.listen((message) {
        if (_markSeenIfNew(message)) {
          onForegroundMessage?.call(message);
        }
      });

      _openedAppSub = _messaging.onMessageOpenedApp.listen((message) {
        if (_markSeenIfNew(message)) {
          _dispatchTap(message, onNotificationTap);
        }
      });

      final initialMessage = await _messaging.getInitialMessage();
      if (initialMessage != null && _markSeenIfNew(initialMessage)) {
        _dispatchTap(initialMessage, onNotificationTap);
      }
    } catch (e) {
      debugPrint('[B11_FCM] initializeForUser failed: ${e.runtimeType}');
    } finally {
      _isInitializing = false;
    }
  }

  Future<void> unlinkForUser(String userId) async {
    if (_isUnlinking || _unlinkedUsers.contains(userId)) {
      if (_activeUserId == userId) {
        _activeUserId = null;
      }
      await _disposeSubscriptions();
      return;
    }
    _isUnlinking = true;
    _unlinkedUsers.add(userId);
    if (_activeUserId == userId) {
      _activeUserId = null;
      _hasRegisteredToken = false;
    }
    await _disposeSubscriptions();
    try {
      await repository
          .unlinkDeviceTokens(userId: userId)
          .timeout(const Duration(seconds: 3));
    } catch (e) {
      if (kDebugMode) {
        debugPrint('FCM token unlink skipped: $e');
      }
    } finally {
      _isUnlinking = false;
    }
  }

  bool _markSeenIfNew(RemoteMessage message) {
    final msgId = message.messageId;
    if (msgId == null || msgId.isEmpty) return true;
    return _seenMessageIds.add(msgId);
  }

  void _dispatchTap(
    RemoteMessage message,
    void Function(NotificationTapDestination tap)? onNotificationTap,
  ) {
    if (onNotificationTap == null) return;
    final resolved = resolveNotificationDestination(
      type: message.data['type'] as String?,
      referenceId: message.data['reference_id'] as String?,
    );
    onNotificationTap(resolved);
  }

  Future<void> _disposeSubscriptions() async {
    await _tokenRefreshSub?.cancel();
    _tokenRefreshSub = null;
    await _foregroundSub?.cancel();
    _foregroundSub = null;
    await _openedAppSub?.cancel();
    _openedAppSub = null;
  }

  Future<void> dispose() async {
    _activeUserId = null;
    _hasRegisteredToken = false;
    await _disposeSubscriptions();
  }
}

final fcmClientServiceProvider = Provider<FcmClientService>((ref) {
  final service = FcmClientService(
    repository: ref.watch(pushNotificationRepositoryProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

final pushNotificationRepositoryProvider =
    Provider<PushNotificationRepository>((ref) {
  final isReady = ref.watch(supabaseReadyProvider);
  if (!isReady) {
    return MockPushNotificationRepository();
  }
  return SupabasePushNotificationRepository(ref.watch(supabaseClientProvider));
});

final notificationPreferencesProvider =
    FutureProvider.autoDispose<NotificationPreferences>((ref) async {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return const NotificationPreferences();
  return ref
      .watch(pushNotificationRepositoryProvider)
      .fetchPreferences(user.uid);
});
