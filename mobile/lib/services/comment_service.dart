import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/comment.dart';
import 'api_service.dart';

class CommentService {
  static const String _baseUrl = 'http://10.0.2.2:3000/api';

  // Create a comment on a project.
  static Future<Comment> createComment({
    required String projectId,
    required String content,
  }) async {
    final response = await http.post(
      Uri.parse('$_baseUrl/projects/$projectId/comments'),
      headers: await ApiService.getAuthHeaders(),
      body: jsonEncode({
        'content': content.trim(),
      }),
    );

    return _parseComment(response);
  }

  // Retrieve project comments with pagination.
  static Future<CommentPage> getComments({
    required String projectId,
    int page = 1,
    int limit = 10,
  }) async {
    final uri = Uri.parse(
      '$_baseUrl/projects/$projectId/comments',
    ).replace(
      queryParameters: {
        'page': page.toString(),
        'limit': limit.toString(),
      },
    );

    final response = await http.get(
      uri,
      headers: await ApiService.getAuthHeaders(),
    );

    final responseData = _getResponseData(response);

    return CommentPage.fromJson(responseData);
  }

  // Update an existing comment.
  static Future<Comment> updateComment({
    required String projectId,
    required String commentId,
    required String content,
  }) async {
    final response = await http.patch(
      Uri.parse(
        '$_baseUrl/projects/$projectId/comments/$commentId',
      ),
      headers: await ApiService.getAuthHeaders(),
      body: jsonEncode({
        'content': content.trim(),
      }),
    );

    return _parseComment(response);
  }

  // Delete a comment and return the remaining comment count.
  static Future<int> deleteComment({
    required String projectId,
    required String commentId,
  }) async {
    final response = await http.delete(
      Uri.parse(
        '$_baseUrl/projects/$projectId/comments/$commentId',
      ),
      headers: await ApiService.getAuthHeaders(),
    );

    final responseData = _getResponseData(response);
    final totalComments = responseData['totalComments'];

    if (totalComments is! int) {
      throw Exception('Total comment count was not received.');
    }

    return totalComments;
  }

  // Convert the API response into a Comment model.
  static Comment _parseComment(http.Response response) {
    final responseData = _getResponseData(response);
    final comment = responseData['comment'];

    if (comment is! Map<String, dynamic>) {
      throw Exception('Comment information was not received.');
    }

    return Comment.fromJson(comment);
  }

  // Retrieve the data object from an API response.
  static Map<String, dynamic> _getResponseData(
    http.Response response,
  ) {
    final data = _handleResponse(response);
    final responseData = data['data'];

    if (responseData is! Map<String, dynamic>) {
      throw Exception('Invalid comment response.');
    }

    return responseData;
  }

  // Handle API responses.
  static Map<String, dynamic> _handleResponse(
    http.Response response,
  ) {
    final Map<String, dynamic> data =
        jsonDecode(response.body) as Map<String, dynamic>;

    if (response.statusCode >= 200 &&
        response.statusCode < 300) {
      return data;
    }

    throw Exception(
      data['message'] ?? 'Something went wrong',
    );
  }
}