import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'package:login_firebase/config/api_config.dart';
import 'package:login_firebase/models/app_notification.dart';
import 'package:login_firebase/models/chat.dart';
import 'package:login_firebase/models/user_profile.dart';

/// Error dari API, berisi pesan yang siap ditampilkan ke user.
class ApiException implements Exception {
  final String message;
  final int? statusCode;

  ApiException(this.message, [this.statusCode]);

  @override
  String toString() => message;
}

class ApiService {
  static Future<Map<String, String>> _authHeaders() async {
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  /// Otomatis ambil base URL "/api/me" dari ApiConfig.login
  static String get _meBaseUrl =>
      ApiConfig.login.replaceFirst(RegExp(r'/login/?$'), '');

  /// Helper request khusus endpoint chat yang melempar ApiException saat gagal.
  static Future<Map<String, dynamic>> _chatRequest(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    try {
      final uri = Uri.parse('$_meBaseUrl$path');
      final headers = await _authHeaders();
      final encodedBody = body != null ? jsonEncode(body) : null;

      final Future<http.Response> request = switch (method) {
        'GET' => http.get(uri, headers: headers),
        'POST' => http.post(uri, headers: headers, body: encodedBody),
        'PATCH' => http.patch(uri, headers: headers, body: encodedBody),
        _ => throw ApiException('HTTP method tidak didukung: $method'),
      };
      final response = await request.timeout(const Duration(seconds: 8));

      Map<String, dynamic> decoded;
      try {
        final raw = jsonDecode(response.body);
        decoded = raw is Map<String, dynamic> ? raw : {};
      } catch (_) {
        decoded = {};
      }

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return decoded;
      }
      throw ApiException(
        decoded['message']?.toString() ??
            'Request gagal (${response.statusCode})',
        response.statusCode,
      );
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException('Gagal terhubung ke server: $e');
    }
  }

  // ================================================================
  //  BAGIAN 1 & 2 — Login, Device, Profil, & Notifikasi (kode lama)
  // ================================================================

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

  static Future<List<AppNotification>> getNotifications({
    bool onlyUnread = false,
  }) async {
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

  // ================================================================
  //  BAGIAN 3 — Chat
  // ================================================================

  /// GET /api/me/contacts?search= — user yang bisa diajak chat.
  static Future<List<ChatUser>> getContacts({String search = ''}) async {
    final query =
        search.isEmpty ? '' : '?search=${Uri.encodeQueryComponent(search)}';
    final json = await _chatRequest('GET', '/contacts$query');
    return (json['data'] as List)
        .map((item) => ChatUser.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  /// GET /api/me/chats — daftar percakapan + total belum dibaca.
  static Future<ChatList> getChats() async {
    final json = await _chatRequest('GET', '/chats');
    final items = (json['data'] as List)
        .map((item) => Conversation.fromJson(item as Map<String, dynamic>))
        .toList();
    return ChatList(
      items: items,
      totalUnread: json['total_unread'] as int? ?? 0,
    );
  }

  /// POST /api/me/chats — buka chat dengan user lain (dibuat jika belum ada).
  static Future<Conversation> openChat(int userId) async {
    final json = await _chatRequest('POST', '/chats', body: {'user_id': userId});
    return Conversation.fromJson(json['data'] as Map<String, dynamic>);
  }

  /// GET /api/me/chats/{id}/messages
  ///   afterId  -> hanya pesan BARU setelah id ini (polling)
  ///   beforeId -> pesan LAMA sebelum id ini (scroll ke atas)
  static Future<MessagePage> getMessages(
    int chatId, {
    int? afterId,
    int? beforeId,
  }) async {
    final params = <String>[
      if (afterId != null) 'after_id=$afterId',
      if (beforeId != null) 'before_id=$beforeId',
    ];
    final query = params.isEmpty ? '' : '?${params.join('&')}';
    final json = await _chatRequest('GET', '/chats/$chatId/messages$query');
    return MessagePage(
      messages: (json['data'] as List)
          .map((item) => ChatMessage.fromJson(item as Map<String, dynamic>))
          .toList(),
      deliveredUpTo: json['delivered_up_to'] as int? ?? 0,
      readUpTo: json['read_up_to'] as int? ?? 0,
      hasMore: json['has_more'] as bool? ?? false,
    );
  }

  /// POST /api/me/chats/{id}/messages — kirim pesan.
  static Future<ChatMessage> sendMessage(
    int chatId,
    String body,
    String clientId,
  ) async {
    final json = await _chatRequest(
      'POST',
      '/chats/$chatId/messages',
      body: {'body': body, 'client_id': clientId},
    );
    return ChatMessage.fromJson(json['data'] as Map<String, dynamic>);
  }

  /// PATCH /api/me/chats/{id}/read — semua pesan di chat ini sudah dibaca.
  static Future<void> markChatRead(int chatId) async {
    await _chatRequest('PATCH', '/chats/$chatId/read');
  }
}
