import '../core/config/api_config.dart';

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/like.dart';
import 'api_service.dart';

class LikeService {
  static const String _baseUrl = ApiConfig.baseUrl;

  // Like a project.
  static Future<LikeStatus> likeProject(String projectId) async {
    final response = await http.post(
      Uri.parse('$_baseUrl/projects/$projectId/like'),
      headers: await ApiService.getAuthHeaders(),
    );

    return _parseLikeStatus(response);
  }

  // Unlike a project.
  static Future<LikeStatus> unlikeProject(String projectId) async {
    final response = await http.delete(
      Uri.parse('$_baseUrl/projects/$projectId/like'),
      headers: await ApiService.getAuthHeaders(),
    );

    return _parseLikeStatus(response);
  }

  // Retrieve the current user's Like status and total Likes.
  static Future<LikeStatus> getLikeStatus(String projectId) async {
    final response = await http.get(
      Uri.parse('$_baseUrl/projects/$projectId/like'),
      headers: await ApiService.getAuthHeaders(),
    );

    return _parseLikeStatus(response);
  }

  // Convert the API response into a LikeStatus model.
  static LikeStatus _parseLikeStatus(http.Response response) {
    final data = _handleResponse(response);
    final responseData = data['data'];

    if (responseData is! Map<String, dynamic>) {
      throw Exception('Invalid Like status response.');
    }

    return LikeStatus.fromJson(responseData);
  }

  // Handle API responses.
  static Map<String, dynamic> _handleResponse(http.Response response) {
    final Map<String, dynamic> data =
        jsonDecode(response.body) as Map<String, dynamic>;

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return data;
    }

    throw Exception(data['message'] ?? 'Something went wrong');
  }
}
