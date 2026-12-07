import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/config/api_config.dart';
import '../../models/ai_generation_result.dart';
import '../api_service.dart';
import '../secure_storage_service.dart';

class GenerativeAiService {
  GenerativeAiService._();

  static const String _baseUrl = ApiConfig.baseUrl;

  static const Duration _timeout = Duration(seconds: 60);

  static Future<AiGenerationResult> generate({
    required AiAction action,
    String? title,
    String? description,
    String? category,
    List<String> skills = const [],
    int? teamSize,
    String? context,
  }) async {
    final token = await SecureStorageService.getToken();

    if (token == null || token.trim().isEmpty) {
      throw const ApiException(
        'Please sign in to use SkillSync AI.',
        statusCode: 401,
      );
    }

    final normalizedSkills = skills
        .map((skill) => skill.trim())
        .where((skill) => skill.isNotEmpty)
        .toSet()
        .toList();

    final body = <String, dynamic>{
      'action': action.value,

      if (title != null && title.trim().isNotEmpty) 'title': title.trim(),

      if (description != null && description.trim().isNotEmpty)
        'description': description.trim(),

      if (category != null && category.trim().isNotEmpty)
        'category': category.trim().toUpperCase(),

      if (normalizedSkills.isNotEmpty) 'skills': normalizedSkills,

      'teamSize': ?teamSize,

      if (context != null && context.trim().isNotEmpty)
        'context': context.trim(),
    };

    final client = http.Client();

    try {
      final response = await client
          .post(
            Uri.parse('$_baseUrl/ai/generate'),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode(body),
          )
          .timeout(_timeout);

      if (await SecureStorageService.getToken() != token) {
        throw const ApiException('Session changed. Please try again.');
      }

      return _handleResponse(response, expectedAction: action);
    } on TimeoutException {
      throw const ApiException(
        'The AI request timed out. Please try again.',
        code: 'AI_REQUEST_TIMEOUT',
      );
    } on http.ClientException {
      throw const ApiException(
        'Unable to connect to the AI service.',
        code: 'AI_CONNECTION_ERROR',
      );
    } finally {
      client.close();
    }
  }

  static AiGenerationResult _handleResponse(
    http.Response response, {
    required AiAction expectedAction,
  }) {
    Map<String, dynamic>? data;

    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));

      if (decoded is Map<String, dynamic>) {
        data = decoded;
      }
    } on FormatException {
      // Handle invalid JSON using the HTTP status.
    }

    final status = response.statusCode;

    if (status >= 200 && status < 300 && data?['success'] == true) {
      final result = data?['data'];

      if (result is! Map<String, dynamic>) {
        throw const ApiException('Invalid AI response from the server.');
      }

      try {
        final generation = AiGenerationResult.fromJson(result);

        if (generation.action != expectedAction) {
          throw const FormatException('Unexpected AI response action.');
        }

        return generation;
      } catch (_) {
        throw const ApiException('Unable to read the generated AI response.');
      }
    }

    final message = data?['message'];
    final code = data?['code'];

    final headerRetry = int.tryParse(response.headers['retry-after'] ?? '');

    final bodyRetry = data?['retryAfterSeconds'];

    final retryAfter = headerRetry ?? (bodyRetry is int ? bodyRetry : null);

    throw ApiException(
      message is String && message.trim().isNotEmpty
          ? message
          : status == 429
          ? 'AI usage limit reached. Please try again later.'
          : 'Unable to generate AI content.',
      statusCode: status,
      code: code is String ? code : null,
      retryAfterSeconds: retryAfter,
    );
  }
}
