import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'package:login_firebase/config/api_config.dart';
import 'package:login_firebase/models/app_notification.dart';
import 'package:login_firebase/models/user_profile.dart';

class ApiService {
  static Future _authHeaders() async {
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  static Future<UserProfile?> loginAndSync() async {
    try {
      final response = await http
          .post(Uri.parse(ApiConfig.login), headers: await _authHeaders())
          .timeout(const Duration(seconds: 8));

      if (response.statusCode == 200 || response.statusCode == 201) {
        final decoded = jsonDecode(response.body);
        final data = decoded['data'] ?? decoded;
        return UserProfile.fromJson(data);
      }
      print('loginAndSync gagal (${response.statusCode}): ${response.body}');
    } catch (e) {
      print('Error loginAndSync: $e');
    }
    return null;
  }

  static Future<bool> registerDevice({
    required String fcmToken,
    String platform = 'android',
    String? deviceName,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse(ApiConfig.devices),
            headers: await _authHeaders(),
            body: jsonEncode({
              'fcm_token': fcmToken,
              'platform': platform,
              if (deviceName != null) 'device_name': deviceName,
            }),
          )
          .timeout(const Duration(seconds: 8));
      return response.statusCode == 200 || response.statusCode == 201;
    } catch (e) {
      print('Error registerDevice: $e');
      return false;
    }
  }

  static Future<bool> unregisterDevice(String fcmToken) async {
    try {
      final response = await http
          .delete(
            Uri.parse(ApiConfig.deleteDevice(fcmToken)),
            headers: await _authHeaders(),
          )
          .timeout(const Duration(seconds: 8));
      return response.statusCode == 200;
    } catch (e) {
      print('Error unregisterDevice: $e');
      return false;
    }
  }

  static Future<UserProfile?> getProfile() async {
    try {
      final response = await http
          .get(Uri.parse(ApiConfig.profile), headers: await _authHeaders())
          .timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final data = decoded['data'] ?? decoded;
        return UserProfile.fromJson(data);
      }
      print('getProfile gagal (${response.statusCode}): ${response.body}');
    } catch (e) {
      print('Error getProfile: $e');
    }
    return null;
  }

  static Future<String?> updateProfile({
    required String name,
    String? nim,
    String? prodi,
  }) async {
    try {
      final payload = {
        'name': name,
        'nim': (nim != null && nim.isNotEmpty) ? nim : null,
        'prodi': (prodi != null && prodi.isNotEmpty) ? prodi : null,
      };

      final response = await http
          .put(
            Uri.parse(ApiConfig.profile),
            headers: await _authHeaders(),
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        return null;
      }
      final decoded = jsonDecode(response.body);
      return decoded['message'] ?? 'Gagal memperbarui profil';
    } catch (e) {
      return 'Gagal terhubung ke server: $e';
    }
  }

  static Future<List<AppNotification>> getNotifications({bool onlyUnread = false}) async {
    try {
      final uri = Uri.parse(ApiConfig.notifications).replace(
        queryParameters: onlyUnread ? {'unread': '1'} : null,
      );

      final response = await http
          .get(uri, headers: await _authHeaders())
          .timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final List list = decoded['data'] ?? [];
        return list.map((item) => AppNotification.fromJson(item)).toList();
      }
      print('getNotifications gagal (${response.statusCode}): ${response.body}');
    } catch (e) {
      print('Error getNotifications: $e');
    }
    return [];
  }

  static Future<bool> markAsRead(int notificationId) async {
    try {
      final response = await http
          .patch(
            Uri.parse(ApiConfig.markNotificationRead(notificationId)),
            headers: await _authHeaders(),
          )
          .timeout(const Duration(seconds: 8));
      return response.statusCode == 200;
    } catch (e) {
      print('Error markAsRead: $e');
      return false;
    }
  }

  static Future<bool> markAllAsRead() async {
    try {
      final response = await http
          .patch(
            Uri.parse(ApiConfig.markAllNotificationsRead),
            headers: await _authHeaders(),
          )
          .timeout(const Duration(seconds: 8));
      return response.statusCode == 200;
    } catch (e) {
      print('Error markAllAsRead: $e');
      return false;
    }
  }
}