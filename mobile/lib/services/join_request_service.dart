
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/join_request.dart';
import 'api_service.dart';

class JoinRequestService {
  static const String _baseUrl = 'http://10.0.2.2:3000/api';

  // Submit a join request.
  static Future<void> submitJoinRequest({
    required String projectId,
    String? message,
  }) async {
    final uri = Uri.parse(
      '$_baseUrl/projects/$projectId/join-requests',
    );

    final response = await http.post(
      uri,
      headers: await ApiService.getAuthHeaders(),
      body: jsonEncode({
        if (message != null && message.trim().isNotEmpty)
          'message': message.trim(),
      }),
    );

    _handleResponse(response);
  }

  // Get all join requests for a project (owner only).
  static Future<List<JoinRequest>> getProjectJoinRequests({
    required String projectId,
  }) async {
    final uri = Uri.parse(
      '$_baseUrl/projects/$projectId/join-requests',
    );

    final response = await http.get(
      uri,
      headers: await ApiService.getAuthHeaders(),
    );

    final Map<String, dynamic> data = _handleResponse(response);

    final List<dynamic> requests =
        data['data']['joinRequests'] as List<dynamic>;

    return requests
        .map(
          (request) => JoinRequest.fromJson(
            request as Map<String, dynamic>,
          ),
        )
        .toList();
  }

  // Accept or reject a join request.
  static Future<void> updateJoinRequest({
    required String projectId,
    required String requestId,
    required String status,
  }) async {
    if (status != 'ACCEPTED' && status != 'REJECTED') {
      throw ArgumentError('Invalid join request status.');
    }

    final uri = Uri.parse(
      '$_baseUrl/projects/$projectId/join-requests/$requestId',
    );

    final response = await http.patch(
      uri,
      headers: await ApiService.getAuthHeaders(),
      body: jsonEncode({
        'status': status,
      }),
    );

    _handleResponse(response);
  }

  // Handle API responses.
  static Map<String, dynamic> _handleResponse(
    http.Response response,
  ) {
    final Map<String, dynamic> data =
        jsonDecode(response.body) as Map<String, dynamic>;

    if (response.statusCode < 200 ||
        response.statusCode >= 300) {
      throw Exception(
        data['message'] ?? 'Something went wrong.',
      );
    }

    return data;
  }
}
