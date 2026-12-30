import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/presentation/providers/auth_providers.dart';

enum PushNotificationEventType {
  matchScheduled('match_scheduled'),
  matchLive('match_live'),
  matchResult('match_result'),
  announcement('announcement'),
  profileReview('profile_review'),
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
    await _client.from('device_push_tokens').upsert(
      {
        'user_id': userId,
        'token': token,
        'platform': platform,
        'provider': provider,
        'is_active': true,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      onConflict: 'user_id,token',
    );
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
