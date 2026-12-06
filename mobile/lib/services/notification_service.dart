import '../core/config/api_config.dart';

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/notification.dart';
import 'api_service.dart';

class NotificationService {
  static const String _baseUrl = ApiConfig.baseUrl;

  static const Duration _timeout = Duration(seconds: 30);

  // 1. Retrieve notifications with pagination.
  static Future<NotificationListResult> getNotifications({
    int page = 1,
    int limit = 20,
    bool unreadOnly = false,
  }) async {
    final uri = Uri.parse('$_baseUrl/notifications').replace(
      queryParameters: {
        'page': page.toString(),
        'limit': limit.toString(),
        'unreadOnly': unreadOnly.toString(),
      },
    );

    final response = await http
        .get(uri, headers: await ApiService.getAuthHeaders())
        .timeout(_timeout);

    final data = _handleResponse(response);

    return NotificationListResult.fromJson(data);
  }

  // 2. Retrieve the total unread notification count.
  static Future<int> getUnreadCount() async {
    final response = await http
        .get(
          Uri.parse('$_baseUrl/notifications/unread-count'),
          headers: await ApiService.getAuthHeaders(),
        )
        .timeout(_timeout);

    final data = _handleResponse(response);

    return (data['unreadCount'] as num).toInt();
  }

  // 3. Mark all notifications as read.
  static Future<NotificationReadResult> markAllAsRead() async {
    final response = await http
        .patch(
          Uri.parse('$_baseUrl/notifications/read-all'),
          headers: await ApiService.getAuthHeaders(),
        )
        .timeout(_timeout);

    final data = _handleResponse(response);

    return NotificationReadResult.fromJson(data);
  }

  // 4. Mark an individual notification as read.
  static Future<AppNotification> markAsRead({
    required String notificationId,
  }) async {
    final id = _encodeId(notificationId);

    final response = await http
        .patch(
          Uri.parse('$_baseUrl/notifications/$id/read'),
          headers: await ApiService.getAuthHeaders(),
        )
        .timeout(_timeout);

    final data = _handleResponse(response);

    return AppNotification.fromJson(
      Map<String, dynamic>.from(data['notification'] as Map),
    );
  }

  // 5. Delete an individual notification.
  static Future<void> deleteNotification({
    required String notificationId,
  }) async {
    final id = _encodeId(notificationId);

    final response = await http
        .delete(
          Uri.parse('$_baseUrl/notifications/$id'),
          headers: await ApiService.getAuthHeaders(),
        )
        .timeout(_timeout);

    _handleResponse(response);
  }

  // Safely encode identifiers used in URL paths.
  static String _encodeId(String value) {
    final id = value.trim();

    if (id.isEmpty || id.length > 191) {
      throw Exception('Invalid notification ID');
    }

    return Uri.encodeComponent(id);
  }

  // Handle the standard backend response structure.
  static Map<String, dynamic> _handleResponse(http.Response response) {
    dynamic decoded;

    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      throw Exception('Invalid server response (${response.statusCode})');
    }

    if (decoded is! Map<String, dynamic>) {
      throw Exception('Invalid server response');
    }

    final successful =
        response.statusCode >= 200 &&
        response.statusCode < 300 &&
        decoded['success'] == true;

    if (!successful) {
      final message = decoded['message'];

      throw Exception(
        message is String ? message : 'Request failed (${response.statusCode})',
      );
    }

    final data = decoded['data'];

    if (data is! Map) {
      throw Exception('Invalid response data');
    }

    return Map<String, dynamic>.from(data);
  }
}
