
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/project.dart';
import 'api_service.dart';

class BookmarkService {
  static const String _baseUrl = 'http://10.0.2.2:3000/api';

  // Bookmark a project.
  static Future<void> bookmarkProject(String projectId) async {
    final response = await http.post(
      Uri.parse('$_baseUrl/projects/$projectId/bookmark'),
      headers: await ApiService.getAuthHeaders(),
    );

    _handleResponse(response);
  }

  // Remove a bookmarked project.
  static Future<void> removeBookmark(String projectId) async {
    final response = await http.delete(
      Uri.parse('$_baseUrl/projects/$projectId/bookmark'),
      headers: await ApiService.getAuthHeaders(),
    );

    _handleResponse(response);
  }

  // Retrieve all bookmarked projects of the logged-in user.
  static Future<List<Project>> getBookmarkedProjects() async {
    final response = await http.get(
      Uri.parse('$_baseUrl/bookmarks/me'),
      headers: await ApiService.getAuthHeaders(),
    );

    final data = _handleResponse(response);
    final responseData = data['data'];

    if (responseData is! Map<String, dynamic>) {
      throw Exception('Invalid bookmarked projects response.');
    }

    final projectsJson = responseData['projects'];

    if (projectsJson is! List) {
      throw Exception('Bookmarked project list was not received.');
    }

    return projectsJson
        .map(
          (project) => Project.fromJson(
            project as Map<String, dynamic>,
          ),
        )
        .toList();
  }

  // Check whether a project is bookmarked.
  static Future<bool> isProjectBookmarked(String projectId) async {
    final response = await http.get(
      Uri.parse('$_baseUrl/projects/$projectId/bookmark'),
      headers: await ApiService.getAuthHeaders(),
    );

    final data = _handleResponse(response);
    final responseData = data['data'];

    if (responseData is! Map<String, dynamic>) {
      throw Exception('Invalid bookmark status response.');
    }

    final isBookmarked = responseData['isBookmarked'];

    if (isBookmarked is! bool) {
      throw Exception('Bookmark status was not received.');
    }

    return isBookmarked;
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
