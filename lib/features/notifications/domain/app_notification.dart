/// In-app notification for profile review decisions and admin alerts.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.recipientId,
    required this.title,
    required this.body,
    required this.type,
    this.requestId,
    this.isRead = false,
    this.createdAt,
  });

  final String id;
  final String recipientId;
  final String title;
  final String body;
  final String type;
  final String? requestId;
  final bool isRead;
  final DateTime? createdAt;

  factory AppNotification.fromSupabase(Map<String, dynamic> row) {
    return AppNotification(
      id: row['id'] as String? ?? '',
      recipientId: row['recipient_user_id'] as String? ?? '',
      title: row['title'] as String? ?? '',
      body: row['body'] as String? ?? '',
      type: row['type'] as String? ?? 'general',
      requestId: row['reference_id'] as String?,
      isRead: row['is_read'] as bool? ?? false,
      createdAt: row['created_at'] != null
          ? DateTime.tryParse(row['created_at'] as String)?.toLocal()
          : null,
    );
  }
}
