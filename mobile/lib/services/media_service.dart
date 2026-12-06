import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/config/api_config.dart';
import '../models/project_attachment.dart';
import 'api_service.dart';
import 'media_picker_service.dart';
import 'secure_storage_service.dart';

class MediaService {
  static const String _baseUrl = ApiConfig.baseUrl;

  static const Duration _uploadTimeout = Duration(seconds: 120);

  static const Duration _requestTimeout = Duration(seconds: 90);

  // Upload or replace the current user's profile picture.
  static Future<String> uploadProfileImage(SelectedMedia media) async {
    _requireImage(media);

    final data = await _upload('/users/me/profile-image', media);

    return _requiredUrl(data, 'profileImageUrl');
  }

  // Remove the current user's profile picture.
  static Future<void> deleteProfileImage() async {
    await _request('DELETE', '/users/me/profile-image');
  }

  // Upload or replace a project's cover image.
  static Future<String> uploadProjectCover({
    required String projectId,
    required SelectedMedia media,
  }) async {
    _requireImage(media);

    final data = await _upload('${_projectPath(projectId)}/cover-image', media);

    return _requiredUrl(data, 'coverImageUrl');
  }

  // Remove a project's cover image.
  static Future<void> deleteProjectCover(String projectId) async {
    await _request('DELETE', '${_projectPath(projectId)}/cover-image');
  }

  // Upload an attachment to a project.
  static Future<ProjectAttachment> uploadAttachment({
    required String projectId,
    required SelectedMedia media,
  }) async {
    if (media.sizeBytes > MediaPickerService.maxAttachmentSize) {
      throw const ApiException('Attachment size must not exceed 10 MB.');
    }

    final data = await _upload('${_projectPath(projectId)}/attachments', media);

    final attachment = data['attachment'];

    if (attachment is! Map<String, dynamic>) {
      throw const ApiException('Invalid attachment upload response.');
    }

    return ProjectAttachment.fromJson(attachment);
  }

  // Retrieve all attachments belonging to a project.
  static Future<List<ProjectAttachment>> getAttachments(
    String projectId,
  ) async {
    final data = await _request(
      'GET',
      '${_projectPath(projectId)}/attachments',
    );

    final attachments = data['attachments'];

    if (attachments is! List) {
      throw const ApiException('Invalid project attachments response.');
    }

    return attachments.map((item) {
      if (item is! Map<String, dynamic>) {
        throw const ApiException('Invalid attachment information.');
      }

      return ProjectAttachment.fromJson(item);
    }).toList();
  }

  // Delete a project attachment.
  static Future<void> deleteAttachment({
    required String projectId,
    required String attachmentId,
  }) async {
    final encodedId = _encodeId(attachmentId);

    await _request(
      'DELETE',
      '${_projectPath(projectId)}/attachments/$encodedId',
    );
  }

  // Open an attachment using an external application.
  static Future<void> openAttachment(ProjectAttachment attachment) async {
    final uri = Uri.tryParse(attachment.fileUrl);

    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const ApiException('Invalid attachment URL.');
    }

    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);

    if (!opened) {
      throw const ApiException('Unable to open the attachment.');
    }
  }

  // Validate image-only upload requests.
  static void _requireImage(SelectedMedia media) {
    const allowedTypes = {'image/jpeg', 'image/png', 'image/webp'};

    if (!allowedTypes.contains(media.mimeType)) {
      throw const ApiException('Only JPEG, PNG and WebP images are allowed.');
    }

    if (media.sizeBytes == 0 ||
        media.sizeBytes > MediaPickerService.maxImageSize) {
      throw const ApiException('Select a valid image no larger than 5 MB.');
    }
  }

  static String _encodeId(String id) {
    final value = id.trim();

    if (value.isEmpty || value.length > 191) {
      throw const ApiException('Invalid resource ID.');
    }

    return Uri.encodeComponent(value);
  }

  static String _projectPath(String projectId) {
    return '/projects/${_encodeId(projectId)}';
  }

  static String _requiredUrl(Map<String, dynamic> data, String key) {
    final value = data[key];

    if (value is! String) {
      throw const ApiException('Media URL was not received.');
    }

    final uri = Uri.tryParse(value);

    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const ApiException('Invalid media URL received from server.');
    }

    return value;
  }

  // Send a multipart upload to the authenticated backend.
  static Future<Map<String, dynamic>> _upload(
    String path,
    SelectedMedia media,
  ) async {
    if (media.bytes.isEmpty) {
      throw const ApiException('The selected file is empty.');
    }

    final client = http.Client();

    try {
      final headers = await ApiService.getAuthHeaders();

      final authorization = headers['Authorization'];

      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$_baseUrl$path'),
      );

      // MultipartRequest sets its own Content-Type
      // header, including the multipart boundary.
      request.headers.addAll(headers);
      request.headers.remove('Content-Type');
      request.headers['Accept'] = 'application/json';

      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          media.bytes,
          filename: media.fileName,
          contentType: MediaType.parse(media.mimeType),
        ),
      );

      final response = await (() async {
        final streamedResponse = await client.send(request);

        return http.Response.fromStream(streamedResponse);
      })().timeout(_uploadTimeout);

      await _ensureSameSession(authorization);

      return _handleResponse(response);
    } on TimeoutException {
      throw const ApiException(
        'Upload timed out. Refresh the media before retrying.',
      );
    } on http.ClientException {
      throw const ApiException('Unable to connect to the upload server.');
    } finally {
      client.close();
    }
  }

  // Send regular authenticated media requests.
  static Future<Map<String, dynamic>> _request(
    String method,
    String path,
  ) async {
    final client = http.Client();

    try {
      final headers = await ApiService.getAuthHeaders();

      final authorization = headers['Authorization'];

      final request = http.Request(method, Uri.parse('$_baseUrl$path'));

      request.headers.addAll(headers);
      request.headers['Accept'] = 'application/json';

      final response = await (() async {
        final streamedResponse = await client.send(request);

        return http.Response.fromStream(streamedResponse);
      })().timeout(_requestTimeout);

      await _ensureSameSession(authorization);

      return _handleResponse(response);
    } on TimeoutException {
      throw const ApiException('Request timed out. Refresh and try again.');
    } on http.ClientException {
      throw const ApiException('Unable to connect to the server.');
    } finally {
      client.close();
    }
  }

  // Prevent an old account's response from being
  // applied after the user changes their session.
  static Future<void> _ensureSameSession(String? authorization) async {
    final currentToken = await SecureStorageService.getToken();

    if (currentToken == null || authorization != 'Bearer $currentToken') {
      throw const ApiException('Session changed. Please try again.');
    }
  }

  // Preserve structured backend error information.
  static Map<String, dynamic> _handleResponse(http.Response response) {
    Map<String, dynamic>? body;

    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));

      if (decoded is Map<String, dynamic>) {
        body = decoded;
      }
    } on FormatException {
      // Handle non-JSON responses below.
    }

    final status = response.statusCode;

    if (status >= 200 && status < 300 && body?['success'] == true) {
      final data = body?['data'];

      if (data is Map<String, dynamic>) {
        return data;
      }

      throw ApiException(
        'Invalid media response from server.',
        statusCode: status,
      );
    }

    final message = body?['message'];
    final code = body?['code'];

    throw ApiException(
      message is String && message.trim().isNotEmpty
          ? message
          : status == 413
          ? 'The selected file is too large.'
          : status == 429
          ? 'Too many requests. Please try again shortly.'
          : 'Unable to complete the media operation.',
      statusCode: status,
      code: code is String ? code : null,
      retryAfterSeconds: int.tryParse(response.headers['retry-after'] ?? ''),
    );
  }
}
