import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/config/api_config.dart';
import '../../models/project.dart';
import '../api_service.dart';
import '../secure_storage_service.dart';

class RecommendationData {
  final String currentUserId;
  final List<String> userSkills;
  final Map<String, double> categoryPreferences;
  final Map<String, int> acceptedCollaboratorCounts;
  final List<Project> projects;

  const RecommendationData({
    required this.currentUserId,
    required this.userSkills,
    required this.categoryPreferences,
    required this.acceptedCollaboratorCounts,
    required this.projects,
  });

  factory RecommendationData.fromJson(Map<String, dynamic> json) {
    return RecommendationData(
      currentUserId: json['currentUserId'] as String,
      userSkills: List<String>.from(json['userSkills'] as List),
      categoryPreferences: (json['categoryPreferences'] as Map<String, dynamic>)
          .map((key, value) => MapEntry(key, (value as num).toDouble())),
      acceptedCollaboratorCounts:
          (json['acceptedCollaboratorCounts'] as Map<String, dynamic>).map(
            (key, value) => MapEntry(key, (value as num).toInt()),
          ),
      projects: (json['projects'] as List)
          .map((item) => Project.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }
}

class RecommendationDataService {
  RecommendationDataService._();

  static const String _baseUrl = ApiConfig.baseUrl;

  static Future<RecommendationData> getRecommendations() async {
    final data = await _request('/recommendations');

    return RecommendationData.fromJson(data);
  }

  static Future<List<String>> getSkills() async {
    final data = await _request('/skills');

    return List<String>.from(data['skills'] as List);
  }

  static Future<List<String>> updateSkills(List<String> skills) async {
    final data = await _request('/skills', body: {'skills': skills});

    return List<String>.from(data['skills'] as List);
  }

  static Future<Map<String, dynamic>> _request(
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final token = await SecureStorageService.getToken();

    if (token == null || token.isEmpty) {
      throw const ApiException('Please sign in to continue.', statusCode: 401);
    }

    final client = http.Client();

    final headers = {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    final uri = Uri.parse('$_baseUrl/ai$path');

    try {
      final response =
          await (body == null
                  ? client.get(uri, headers: headers)
                  : client.put(uri, headers: headers, body: jsonEncode(body)))
              .timeout(const Duration(seconds: 30));

      if (await SecureStorageService.getToken() != token) {
        throw const ApiException('Session changed. Please try again.');
      }

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));

      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Invalid response');
      }

      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          decoded['success'] == true &&
          decoded['data'] is Map<String, dynamic>) {
        return decoded['data'] as Map<String, dynamic>;
      }

      throw ApiException(
        decoded['message']?.toString() ?? 'Unable to complete the request.',
        statusCode: response.statusCode,
        code: decoded['code']?.toString(),
        retryAfterSeconds: int.tryParse(response.headers['retry-after'] ?? ''),
      );
    } on TimeoutException {
      throw const ApiException('Request timed out. Please try again.');
    } on http.ClientException {
      throw const ApiException('Unable to connect to the server.');
    } on FormatException {
      throw const ApiException('Invalid response received from the server.');
    } finally {
      client.close();
    }
  }
}
