import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/config/api_config.dart';
import 'secure_storage_service.dart';

class GraphQLException implements Exception {
  final String message;
  final String? code;
  final int? statusCode;

  const GraphQLException(this.message, {this.code, this.statusCode});

  @override
  String toString() => message;
}

class GraphQLService {
  static const String _endpoint = '${ApiConfig.baseUrl}/graphql';

  static Future<Map<String, dynamic>> query({
    required String document,
    Map<String, dynamic> variables = const {},
    String? operationName,
  }) async {
    final token = await SecureStorageService.getToken();

    if (token == null || token.trim().isEmpty) {
      throw const GraphQLException(
        'Authentication is required.',
        code: 'UNAUTHENTICATED',
        statusCode: 401,
      );
    }

    final client = http.Client();

    try {
      final response = await client
          .post(
            Uri.parse(_endpoint),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'query': document,
              'variables': variables,
              'operationName': ?operationName,
            }),
          )
          .timeout(const Duration(seconds: 30));

      final currentToken = await SecureStorageService.getToken();

      if (currentToken != token) {
        throw const GraphQLException(
          'Your session has changed. Please try again.',
          code: 'SESSION_CHANGED',
        );
      }

      return _handleResponse(response);
    } on TimeoutException {
      throw const GraphQLException(
        'The GraphQL request timed out. Please try again.',
        code: 'REQUEST_TIMEOUT',
      );
    } on http.ClientException {
      throw const GraphQLException(
        'Unable to connect to the SkillSync server.',
        code: 'CONNECTION_ERROR',
      );
    } finally {
      client.close();
    }
  }

  static Map<String, dynamic> _handleResponse(http.Response response) {
    dynamic decoded;

    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw GraphQLException(
        'Invalid response from the SkillSync server.',
        statusCode: response.statusCode,
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw GraphQLException(
        'Unexpected GraphQL response.',
        statusCode: response.statusCode,
      );
    }

    // Handle GraphQL execution and validation errors.
    final errors = decoded['errors'];

    if (errors is List && errors.isNotEmpty) {
      final firstError = errors.first;

      if (firstError is Map) {
        final extensions = firstError['extensions'];

        throw GraphQLException(
          firstError['message']?.toString() ?? 'GraphQL request failed.',
          code: extensions is Map ? extensions['code']?.toString() : null,
          statusCode: response.statusCode,
        );
      }

      throw GraphQLException(
        'GraphQL request failed.',
        statusCode: response.statusCode,
      );
    }

    // Handle errors from existing Express middleware.
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw GraphQLException(
        decoded['message']?.toString() ?? 'Unable to complete the request.',
        code:
            decoded['code']?.toString() ??
            (response.statusCode == 401 ? 'UNAUTHENTICATED' : null),
        statusCode: response.statusCode,
      );
    }

    final data = decoded['data'];

    if (data is! Map<String, dynamic>) {
      throw const GraphQLException('GraphQL response data was not received.');
    }

    return data;
  }
}
