import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/config/api_config.dart';
import '../models/project.dart';
import 'api_service.dart';

class ProjectService {
  static const String _baseUrl = ApiConfig.baseUrl;

  // Discover projects with optional search, category,
  // skills, and location filters.
  static Future<List<Project>> getProjects({
    int page = 1,
    int limit = 10,
    String? category,
    String? search,
    List<String>? skills,
    String? location,
  }) async {
    final selectedSkills = skills
        ?.map((skill) => skill.trim())
        .where((skill) => skill.isNotEmpty)
        .toList();

    final queryParameters = <String, String>{
      'page': page.toString(),
      'limit': limit.toString(),
      if (category != null && category.isNotEmpty) 'category': category,
      if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      if (selectedSkills != null && selectedSkills.isNotEmpty)
        'skills': selectedSkills.join(','),
      if (location != null && location.trim().isNotEmpty)
        'location': location.trim(),
    };

    final uri = Uri.parse('$_baseUrl/projects')
        .replace(queryParameters: queryParameters);

    final response = await http.get(
      uri,
      headers: await ApiService.getAuthHeaders(),
    );

    final data = _handleResponse(response);
    final responseData = data['data'];

    if (responseData is! Map<String, dynamic>) {
      throw Exception('Invalid projects response from server.');
    }

    final projectsJson = responseData['projects'];

    if (projectsJson is! List) {
      throw Exception('Project list was not received.');
    }

    return projectsJson
        .map((project) => Project.fromJson(project as Map<String, dynamic>))
        .toList();
  }

  // Retrieve owned projects and optionally accepted collaborations.
  static Future<List<Project>> getMyProjects({
    int page = 1,
    int limit = 10,
    bool includeCollaborations = false,
  }) async {
    final uri = Uri.parse('$_baseUrl/projects/my').replace(
      queryParameters: {
        'page': page.toString(),
        'limit': limit.toString(),
        if (includeCollaborations) 'includeCollaborations': 'true',
      },
    );

    final response = await http
        .get(uri, headers: await ApiService.getAuthHeaders())
        .timeout(const Duration(seconds: 30));

    final data = _handleResponse(response);
    final responseData = data['data'];

    if (responseData is! Map<String, dynamic>) {
      throw Exception('Invalid My Projects response from server.');
    }

    final projectsJson = responseData['projects'];

    if (projectsJson is! List) {
      throw Exception('Your project list was not received.');
    }

    return projectsJson
        .map((project) => Project.fromJson(project as Map<String, dynamic>))
        .toList();
  }

  // Retrieve all owned and accepted projects across pages.
  static Future<List<Project>> getAllMyProjects({
    bool includeCollaborations = false,
  }) async {
    const pageSize = 50;
    final projects = <Project>[];
    final seenProjectIds = <String>{};

    var page = 1;

    while (true) {
      final batch = await getMyProjects(
        page: page,
        limit: pageSize,
        includeCollaborations: includeCollaborations,
      );

      var addedCount = 0;

      for (final project in batch) {
        if (seenProjectIds.add(project.id)) {
          projects.add(project);
          addedCount++;
        }
      }

      if (batch.length < pageSize) {
        break;
      }

      if (addedCount == 0) {
        throw Exception('The server returned duplicate project pages.');
      }

      page++;
    }

    return projects;
  }

  // Retrieve details of a single project.
  static Future<Project> getProjectById(String projectId) async {
    final response = await http.get(
      Uri.parse('$_baseUrl/projects/$projectId'),
      headers: await ApiService.getAuthHeaders(),
    );

    final data = _handleResponse(response);
    final responseData = data['data'];

    if (responseData is! Map<String, dynamic>) {
      throw Exception('Invalid project details response.');
    }

    final projectJson = responseData['project'];

    if (projectJson is! Map<String, dynamic>) {
      throw Exception('Project information was not received.');
    }

    return Project.fromJson(projectJson);
  }

  // Create a new project with optional map location and YouTube video.
  static Future<Project> createProject({
    required String title,
    required String description,
    required String category,
    required List<String> skills,
    String? location,
    double? latitude,
    double? longitude,
    String? youtubeVideoId,
    int teamSize = 2,
    String? deadline,
  }) async {
    final response = await http.post(
      Uri.parse('$_baseUrl/projects'),
      headers: await ApiService.getAuthHeaders(),
      body: jsonEncode({
        'title': title,
        'description': description,
        'category': category,
        'skills': skills,
        'location': location,
        'latitude': latitude,
        'longitude': longitude,
        'youtubeVideoId': youtubeVideoId,
        'teamSize': teamSize,
        'deadline': deadline,
      }),
    );

    final data = _handleResponse(response);
    final responseData = data['data'];

    if (responseData is! Map<String, dynamic>) {
      throw Exception('Invalid project creation response.');
    }

    final projectJson = responseData['project'];

    if (projectJson is! Map<String, dynamic>) {
      throw Exception('Created project information was not received.');
    }

    return Project.fromJson(projectJson);
  }

  // Update an existing project.
  // The updates map also supports latitude, longitude and youtubeVideoId.
  // Explicit null values remove previously saved optional fields.
  static Future<Project> updateProject({
    required String projectId,
    required Map<String, dynamic> updates,
  }) async {
    final response = await http.patch(
      Uri.parse('$_baseUrl/projects/$projectId'),
      headers: await ApiService.getAuthHeaders(),
      body: jsonEncode(updates),
    );

    final data = _handleResponse(response);
    final responseData = data['data'];

    if (responseData is! Map<String, dynamic>) {
      throw Exception('Invalid project update response.');
    }

    final projectJson = responseData['project'];

    if (projectJson is! Map<String, dynamic>) {
      throw Exception('Updated project information was not received.');
    }

    return Project.fromJson(projectJson);
  }

  // Update the lifecycle status of a project.
  static Future<Project> updateProjectStatus({
    required String projectId,
    required String status,
  }) async {
    const allowedStatuses = {'IN_PROGRESS', 'COMPLETED', 'CANCELLED'};

    if (!allowedStatuses.contains(status)) {
      throw ArgumentError('Invalid project status.');
    }

    final response = await http
        .patch(
          Uri.parse(
            '$_baseUrl/projects/${Uri.encodeComponent(projectId)}/status',
          ),
          headers: await ApiService.getAuthHeaders(),
          body: jsonEncode({'status': status}),
        )
        .timeout(const Duration(seconds: 30));

    final data = _handleResponse(response);
    final responseData = data['data'];

    if (responseData is! Map<String, dynamic>) {
      throw Exception('Invalid project status response.');
    }

    final projectJson = responseData['project'];

    if (projectJson is! Map<String, dynamic>) {
      throw Exception('Updated project information was not received.');
    }

    return Project.fromJson(projectJson);
  }

  // Delete an existing project.
  static Future<void> deleteProject(String projectId) async {
    final response = await http.delete(
      Uri.parse('$_baseUrl/projects/$projectId'),
      headers: await ApiService.getAuthHeaders(),
    );

    _handleResponse(response);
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
