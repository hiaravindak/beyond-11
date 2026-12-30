import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/app_notification.dart';
import 'notification_repository.dart';

class SupabaseNotificationRepository implements NotificationRepository {
  SupabaseNotificationRepository({required this.client});

  final SupabaseClient client;

  @override
  Stream<List<AppNotification>> watchUserNotifications(String uid) {
    return client
        .from('notifications')
        .stream(primaryKey: ['id'])
        .eq('recipient_user_id', uid)
        .order('created_at', ascending: false)
        .limit(50)
        .map((rows) => rows.map(AppNotification.fromSupabase).toList());
  }

  @override
  Future<void> markAsRead(String notificationId) async {
    await client.rpc(
      'mark_notification_read',
      params: {'p_notification_id': notificationId},
    );
  }

  @override
  Future<void> markAllAsRead(String uid) async {
    await client
        .from('notifications')
        .update({'is_read': true})
        .eq('recipient_user_id', uid)
        .eq('is_read', false);
  }
}
