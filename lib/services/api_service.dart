import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'package:login_firebase/config/api_config.dart';
import 'package:login_firebase/models/app_notification.dart';
import 'package:login_firebase/models/user_profile.dart';

class ApiService {
  // Mengambil Firebase ID Token terbaru untuk header Authorization: Bearer <token>
  static Future> _authHeaders() async {
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  // 1. POST /api/me/login — Wajib dipanggil saat login sebelum endpoint lain
  static Future<UserProfile?> loginAndSync() async {
    final response = await http.post(
      Uri.parse(ApiConfig.login),
      headers: await _authHeaders(),
    );

    if (response.statusCode == 200 || response.statusCode == 201) {
      final decoded = jsonDecode(response.body);
      final data = decoded['data'] ?? decoded;
      return UserProfile.fromJson(data);
    }
    return null;
  }

  // 2. POST /api/me/devices — Daftarkan FCM Token perangkat ke MySQL
  static Future<bool> registerDevice({
    required String fcmToken,
    String platform = 'android',
    String? deviceName,
  }) async {
    final response = await http.post(
      Uri.parse(ApiConfig.devices),
      headers: await _authHeaders(),
      body: jsonEncode({
        'fcm_token': fcmToken,
        'platform': platform,
        if (deviceName != null) 'device_name': deviceName,
      }),
    );
    return response.statusCode == 200 || response.statusCode == 201;
  }

  // 3. DELETE /api/me/devices/<fcm_token> — Hapus FCM Token saat logout
  static Future<bool> unregisterDevice(String fcmToken) async {
    final response = await http.delete(
      Uri.parse(ApiConfig.deleteDevice(fcmToken)),
      headers: await _authHeaders(),
    );
    return response.statusCode == 200;
  }

  // 4. GET /api/me — Ambil profil user dari MySQL
  static Future<UserProfile?> getProfile() async {
    final response = await http.get(
      Uri.parse(ApiConfig.profile),
      headers: await _authHeaders(),
    );

    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      final data = decoded['data'] ?? decoded;
      return UserProfile.fromJson(data);
    }
    return null;
  }

  // 5. PUT /api/me — Perbarui profil (mengembalikan pesan error jika validasi/NIM gagal)
  static Future<String?> updateProfile({
    required String name,
    String? nim,
    String? prodi,
  }) async {
    final payload = <String, dynamic>{
      'name': name,
      'nim': (nim != null && nim.isNotEmpty) ? nim : null,
      'prodi': (prodi != null && prodi.isNotEmpty) ? prodi : null,
    };

    final response = await http.put(
      Uri.parse(ApiConfig.profile),
      headers: await _authHeaders(),
      body: jsonEncode(payload),
    );

    if (response.statusCode == 200) {
      return null; // null berarti sukses
    }
    final decoded = jsonDecode(response.body);
    return decoded['message'] ?? 'Gagal memperbarui profil';
  }

  // 6. GET /api/me/notifications — Ambil kotak masuk notifikasi
  static Future<List<AppNotification>> getNotifications({bool onlyUnread = false}) async {
    final uri = Uri.parse(ApiConfig.notifications).replace(
      queryParameters: onlyUnread ? {'unread': '1'} : null,
    );

    final response = await http.get(uri, headers: await _authHeaders());

    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      final List list = decoded['data'] ?? [];
      return list.map((item) => AppNotification.fromJson(item)).toList();
    }
    return [];
  }

  // 7. PATCH /api/me/notifications/<id>/read — Tandai satu notifikasi dibaca
  static Future<bool> markAsRead(int notificationId) async {
    final response = await http.patch(
      Uri.parse(ApiConfig.markNotificationRead(notificationId)),
      headers: await _authHeaders(),
    );
    return response.statusCode == 200;
  }

  // 8. PATCH /api/me/notifications/read-all — Tandai semua notifikasi dibaca
  static Future<bool> markAllAsRead() async {
    final response = await http.patch(
      Uri.parse(ApiConfig.markAllNotificationsRead),
      headers: await _authHeaders(),
    );
    return response.statusCode == 200;
  }
}