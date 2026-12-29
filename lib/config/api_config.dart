class ApiConfig {
  // Bisa diganti saat build tanpa edit kode lewat:
  // flutter build apk --release --dart-define=API_ALAMAT_URL=https://url-baru/api
  static const String baseUrl = String.fromEnvironment(
    'API_ALAMAT_URL',
    defaultValue: 'https://sturdily-doormat-gauging.ngrok-free.dev/api',
  );

  static const String login = '$baseUrl/me/login';
  static const String profile = '$baseUrl/me';
  static const String devices = '$baseUrl/me/devices';
  static String deleteDevice(String fcmToken) => '$baseUrl/me/devices/$fcmToken';

  static const String notifications = '$baseUrl/me/notifications';
  static String markNotificationRead(int id) => '$baseUrl/me/notifications/$id/read';
  static const String markAllNotificationsRead = '$baseUrl/me/notifications/read-all';
}
