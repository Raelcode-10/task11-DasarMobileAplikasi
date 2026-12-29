class ApiConfig {
  // Gunakan 10.0.2.2 jika memakai Android Emulator.
  // Jika memakai HP fisik, ganti dengan IPv4 Wi-Fi laptop (cek lewat cmd: ipconfig),
  // contoh: 'http://192.168.1.15:5000/api'
  static const String baseUrl = 'https://sturdily-doormat-gauging.ngrok-free.dev/api';


  static const String login = '$baseUrl/me/login';
  static const String profile = '$baseUrl/me';
  static const String devices = '$baseUrl/me/devices';
  static String deleteDevice(String fcmToken) => '$baseUrl/me/devices/$fcmToken';

  static const String notifications = '$baseUrl/me/notifications';
  static String markNotificationRead(int id) => '$baseUrl/me/notifications/$id/read';
  static const String markAllNotificationsRead = '$baseUrl/me/notifications/read-all';
}