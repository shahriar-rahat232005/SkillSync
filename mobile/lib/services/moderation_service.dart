import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/config/api_config.dart';
import 'api_service.dart';
import 'secure_storage_service.dart';

class ModerationService {
  static const String _baseUrl = ApiConfig.baseUrl;
  static const Duration _timeout = Duration(seconds: 30);

  static const Map<String, String> reportReasons = {
    'SPAM': 'Spam',
    'HARASSMENT': 'Harassment',
    'INAPPROPRIATE_CONTENT': 'Inappropriate content',
    'FRAUD': 'Fraud',
    'IMPERSONATION': 'Impersonation',
    'MISLEADING_INFORMATION': 'Misleading information',
    'OTHER': 'Other',
  };

  static const Map<String, String> reportStatuses = {
    'PENDING': 'Pending',
    'UNDER_REVIEW': 'Under review',
    'RESOLVED': 'Resolved',
    'DISMISSED': 'Dismissed',
  };

  static Future<Map<String, dynamic>> createReport({
    required String targetType,
    required String targetId,
    required String reason,
    String? description,
  }) async {
    final data = await _request(
      method: 'POST',
      path: '/reports',
      body: {
        'targetType': targetType,
        'targetId': targetId,
        'reason': reason,
        if (description != null && description.trim().isNotEmpty)
          'description': description.trim(),
      },
    );

    return Map<String, dynamic>.from(data['report'] as Map);
  }

  static Future<Map<String, dynamic>> getMyReports({
    int page = 1,
    int limit = 20,
    String? status,
    String? targetType,
  }) {
    return _request(
      method: 'GET',
      path: '/reports/me',
      query: {
        'page': page.toString(),
        'limit': limit.toString(),
        'status': ?status,
        'targetType': ?targetType,
      },
    );
  }

  static Future<Map<String, dynamic>> getReport({
    required String reportId,
  }) async {
    final data = await _request(
      method: 'GET',
      path: '/reports/${_encodeId(reportId)}',
    );

    return Map<String, dynamic>.from(data['report'] as Map);
  }

  static Future<Map<String, dynamic>> blockUser({required String userId}) {
    return _request(method: 'POST', path: '/blocks', body: {'userId': userId});
  }

  static Future<Map<String, dynamic>> unblockUser({required String userId}) {
    return _request(method: 'DELETE', path: '/blocks/${_encodeId(userId)}');
  }

  static Future<Map<String, dynamic>> getBlockedUsers({
    int page = 1,
    int limit = 20,
  }) {
    return _request(
      method: 'GET',
      path: '/blocks/me',
      query: {'page': page.toString(), 'limit': limit.toString()},
    );
  }

  static Future<Map<String, dynamic>> getBlockStatus({required String userId}) {
    return _request(method: 'GET', path: '/blocks/${_encodeId(userId)}/status');
  }

  static String _encodeId(String value) {
    final id = value.trim();

    if (id.isEmpty || id.length > 191) {
      throw const ApiException('Invalid identifier');
    }

    return Uri.encodeComponent(id);
  }

  static Future<Map<String, dynamic>> _request({
    required String method,
    required String path,
    Map<String, String>? query,
    Map<String, dynamic>? body,
  }) async {
    final headers = await ApiService.getAuthHeaders();
    final authorization = headers['Authorization'];

    final uri = Uri.parse('$_baseUrl$path').replace(queryParameters: query);

    late final http.Response response;

    switch (method) {
      case 'GET':
        response = await http.get(uri, headers: headers).timeout(_timeout);
        break;

      case 'POST':
        response = await http
            .post(uri, headers: headers, body: jsonEncode(body))
            .timeout(_timeout);
        break;

      case 'DELETE':
        response = await http.delete(uri, headers: headers).timeout(_timeout);
        break;

      default:
        throw const ApiException('Unsupported request method');
    }

    final currentToken = await SecureStorageService.getToken();

    if (currentToken == null || authorization != 'Bearer $currentToken') {
      throw const ApiException(
        'Your session has changed. Please try again.',
        code: 'SESSION_CHANGED',
      );
    }

    dynamic decoded;

    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      throw ApiException(
        'Invalid server response',
        statusCode: response.statusCode,
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw const ApiException('Invalid server response');
    }

    final successful =
        response.statusCode >= 200 &&
        response.statusCode < 300 &&
        decoded['success'] == true;

    if (!successful) {
      throw ApiException(
        decoded['message'] is String
            ? decoded['message'] as String
            : 'Request failed (${response.statusCode})',
        statusCode: response.statusCode,
        code: decoded['code'] is String ? decoded['code'] as String : null,
      );
    }

    final data = decoded['data'];

    if (data is! Map) {
      throw const ApiException('Invalid response data');
    }

    return Map<String, dynamic>.from(data);
  }
}
