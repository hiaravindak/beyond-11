import '../domain/app_notification.dart';

abstract interface class NotificationRepository {
  Stream<List<AppNotification>> watchUserNotifications(String uid);
  Future<void> markAsRead(String notificationId);
  Future<void> markAllAsRead(String uid);
}

class UnconfiguredNotificationRepository implements NotificationRepository {
  @override
  Stream<List<AppNotification>> watchUserNotifications(String uid) =>
      Stream.value(const []);

  @override
  Future<void> markAsRead(String notificationId) async {}

  @override
  Future<void> markAllAsRead(String uid) async {}
}
