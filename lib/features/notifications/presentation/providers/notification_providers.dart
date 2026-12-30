import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/mock/mock_repositories.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/notification_repository.dart';
import '../../data/supabase_notification_repository.dart';
import '../../domain/app_notification.dart';

final notificationRepositoryProvider = Provider<NotificationRepository>((ref) {
  final isReady = ref.watch(supabaseReadyProvider);
  if (!isReady) {
    return MockNotificationRepository(ref.watch(mockClubStoreProvider));
  }
  return SupabaseNotificationRepository(
    client: ref.watch(supabaseClientProvider),
  );
});

final userNotificationsProvider = StreamProvider<List<AppNotification>>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return Stream.value(const []);
  return ref
      .watch(notificationRepositoryProvider)
      .watchUserNotifications(user.uid);
});

final unreadNotificationCountProvider = Provider<int>((ref) {
  final items = ref.watch(userNotificationsProvider).value ?? const [];
  return items.where((n) => !n.isRead).length;
});
