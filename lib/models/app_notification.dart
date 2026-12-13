class AppNotification {
  final int id;
  final String title;
  final String body;
  final String? imageUrl;
  final String? targetType;
  final bool isRead;
  final String createdAt;
  final String? readAt;

  AppNotification({
    required this.id,
    required this.title,
    required this.body,
    this.imageUrl,
    this.targetType,
    required this.isRead,
    required this.createdAt,
    this.readAt,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    return AppNotification(
      id: json['id'] ?? 0,
      title: json['title'] ?? 'Tanpa Judul',
      body: json['body'] ?? '',
      imageUrl: json['image_url'],
      targetType: json['target_type'],
      isRead: json['is_read'] == true || json['is_read'] == 1,
      createdAt: json['created_at'] ?? '',
      readAt: json['read_at'],
    );
  }
}