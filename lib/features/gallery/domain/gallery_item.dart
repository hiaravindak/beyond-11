enum GalleryMediaType {
  photo('Photo'),
  highlight('Highlight');

  const GalleryMediaType(this.label);
  final String label;

  static GalleryMediaType fromString(String? value) {
    return value == 'highlight'
        ? GalleryMediaType.highlight
        : GalleryMediaType.photo;
  }
}

class GalleryItem {
  const GalleryItem({
    required this.id,
    required this.title,
    required this.mediaType,
    required this.mediaUrl,
    required this.uploadedBy,
    this.caption,
    this.thumbnailUrl,
    this.matchId,
    this.createdAt,
  });

  final String id;
  final String title;
  final String? caption;
  final GalleryMediaType mediaType;
  final String mediaUrl;
  final String? thumbnailUrl;
  final String? matchId;
  final String uploadedBy;
  final DateTime? createdAt;

  factory GalleryItem.fromSupabase(Map<String, dynamic> row) {
    return GalleryItem(
      id: row['id'] as String? ?? '',
      title: row['title'] as String? ?? '',
      caption: row['caption'] as String?,
      mediaType: GalleryMediaType.fromString(row['media_type'] as String?),
      mediaUrl: row['media_url'] as String? ?? '',
      thumbnailUrl: row['thumbnail_url'] as String?,
      matchId: row['match_id'] as String?,
      uploadedBy: row['uploaded_by'] as String? ?? '',
      createdAt: row['created_at'] != null
          ? DateTime.tryParse(row['created_at'] as String)?.toLocal()
          : null,
    );
  }

  Map<String, dynamic> toSupabase() => {
        'title': title,
        'caption': caption,
        'media_type': mediaType.name,
        'media_url': mediaUrl,
        'thumbnail_url': thumbnailUrl,
        'match_id': matchId,
        'uploaded_by': uploadedBy,
      };
}
