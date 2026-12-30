enum AnnouncementCategory {
  matchDay('Match Day'),
  practice('Practice'),
  tournament('Tournament'),
  meeting('Meeting'),
  importantUpdate('Important Update'),
  general('General');

  const AnnouncementCategory(this.label);
  final String label;

  static AnnouncementCategory fromString(String? value) {
    return AnnouncementCategory.values.firstWhere(
      (c) => c.name == value || c.label.toLowerCase() == value?.toLowerCase(),
      orElse: () => AnnouncementCategory.general,
    );
  }
}

class Announcement {
  const Announcement({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.announcementDate,
    required this.publishedBy,
    this.publishedByName = 'AK',
    this.publishedAt,
    this.expiryDate,
    this.imageUrl,
    this.matchId,
    this.sendPushNotification = true,
    this.pushSent = false,
  });

  final String id;
  final String title;
  final String description;
  final AnnouncementCategory category;
  final DateTime announcementDate;
  final String publishedBy;
  final String publishedByName;
  final DateTime? publishedAt;
  final DateTime? expiryDate;
  final String? imageUrl;
  final String? matchId;
  final bool sendPushNotification;
  final bool pushSent;

  bool isActiveAt(DateTime now) =>
      expiryDate == null || expiryDate!.isAfter(now);

  factory Announcement.fromSupabase(Map<String, dynamic> row) {
    return Announcement(
      id: row['id'] as String? ?? '',
      title: row['title'] as String? ?? '',
      description: row['description'] as String? ?? '',
      category: AnnouncementCategory.fromString(row['category'] as String?),
      announcementDate: row['announcement_date'] != null
          ? DateTime.parse(row['announcement_date'] as String).toLocal()
          : DateTime.now(),
      publishedBy: row['published_by'] as String? ?? '',
      publishedByName: row['published_by_name'] as String? ?? 'AK',
      publishedAt: row['published_at'] != null
          ? DateTime.tryParse(row['published_at'] as String)?.toLocal()
          : null,
      expiryDate: row['expiry_date'] != null
          ? DateTime.tryParse(row['expiry_date'] as String)?.toLocal()
          : null,
      imageUrl: row['image_url'] as String?,
      matchId: row['match_id'] as String?,
      sendPushNotification: row['send_push_notification'] as bool? ?? false,
      pushSent: row['push_sent'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toSupabase() => {
        'title': title,
        'description': description,
        'category': category.name,
        'announcement_date': announcementDate.toUtc().toIso8601String(),
        'published_by': publishedBy,
        'published_by_name': publishedByName,
        'expiry_date': expiryDate?.toUtc().toIso8601String(),
        'image_url': imageUrl,
        'match_id': matchId,
        'send_push_notification': sendPushNotification,
      };
}
