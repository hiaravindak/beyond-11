import '../domain/app_notification.dart';

abstract interface class NotificationRepository {
  Stream<List<AppNotification>> watchUserNotifications(String uid);
  Future<void> markAsRead(String notificationId);
}

class UnconfiguredNotificationRepository implements NotificationRepository {
  @override
  Stream<List<AppNotification>> watchUserNotifications(String uid) =>
      Stream.value(const []);

  @override
  Future<void> markAsRead(String notificationId) async {}
}
