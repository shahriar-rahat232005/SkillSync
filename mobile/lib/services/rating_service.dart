
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/rating.dart';
import 'api_service.dart';

class RatingService {
  static const String _baseUrl =
      'http://10.0.2.2:3000/api';

  static const Duration _timeout = Duration(seconds: 30);

  // Retrieve eligible collaborators for a completed project.
  static Future<RatingCandidatesResult> getRatingCandidates({
    required String projectId,
  }) async {
    final response = await http
        .get(
          Uri.parse(
            '$_baseUrl/projects/${Uri.encodeComponent(projectId)}/rating-candidates',
          ),
          headers: await ApiService.getAuthHeaders(),
        )
        .timeout(_timeout);

    final data = _getResponseData(response);

    return RatingCandidatesResult.fromJson(data);
  }

  // Submit a new collaborator rating.
  static Future<Rating> createRating({
    required String projectId,
    required String recipientId,
    required int score,
    String? review,
  }) async {
    _validateRating(score, review);

    final response = await http
        .post(
          Uri.parse(
            '$_baseUrl/projects/${Uri.encodeComponent(projectId)}/ratings',
          ),
          headers: await ApiService.getAuthHeaders(),
          body: jsonEncode({
            'recipientId': recipientId,
            'score': score,
            'review': _normalizeReview(review),
          }),
        )
        .timeout(_timeout);

    return _parseRating(response);
  }

  // Update an existing rating.
  static Future<Rating> updateRating({
    required String ratingId,
    required int score,
    String? review,
  }) async {
    _validateRating(score, review);

    final response = await http
        .patch(
          Uri.parse(
            '$_baseUrl/ratings/${Uri.encodeComponent(ratingId)}',
          ),
          headers: await ApiService.getAuthHeaders(),
          body: jsonEncode({
            'score': score,
            'review': _normalizeReview(review),
          }),
        )
        .timeout(_timeout);

    return _parseRating(response);
  }

  // Delete a previously submitted rating.
  static Future<void> deleteRating({
    required String ratingId,
  }) async {
    final response = await http
        .delete(
          Uri.parse(
            '$_baseUrl/ratings/${Uri.encodeComponent(ratingId)}',
          ),
          headers: await ApiService.getAuthHeaders(),
        )
        .timeout(_timeout);

    _handleResponse(response);
  }

  // Retrieve received ratings, summary and pagination.
  static Future<UserRatingsResult> getUserRatings({
    required String userId,
    int page = 1,
    int limit = 10,
  }) async {
    if (page < 1 || page > 1000000) {
      throw ArgumentError('Invalid page number.');
    }

    if (limit < 1 || limit > 50) {
      throw ArgumentError(
        'Page size must be between 1 and 50.',
      );
    }

    final uri = Uri.parse(
      '$_baseUrl/users/${Uri.encodeComponent(userId)}/ratings',
    ).replace(
      queryParameters: {
        'page': page.toString(),
        'limit': limit.toString(),
      },
    );

    final response = await http
        .get(
          uri,
          headers: await ApiService.getAuthHeaders(),
        )
        .timeout(_timeout);

    final data = _getResponseData(response);

    return UserRatingsResult.fromJson(data);
  }

  // Retrieve only the rating summary for a user profile.
  static Future<RatingSummary> getRatingSummary({
    required String userId,
  }) async {
    final result = await getUserRatings(
      userId: userId,
      page: 1,
      limit: 1,
    );

    return result.summary;
  }

  // Validate rating input before sending a request.
  static void _validateRating(
    int score,
    String? review,
  ) {
    if (score < 1 || score > 5) {
      throw ArgumentError(
        'Rating must be between 1 and 5.',
      );
    }

    if (review != null && review.trim().length > 500) {
      throw ArgumentError(
        'Review must not exceed 500 characters.',
      );
    }
  }

  // Convert an empty review into null.
  static String? _normalizeReview(String? review) {
    final normalized = review?.trim();

    if (normalized == null || normalized.isEmpty) {
      return null;
    }

    return normalized;
  }

  // Convert the API response into a Rating model.
  static Rating _parseRating(http.Response response) {
    final data = _getResponseData(response);
    final rating = data['rating'];

    if (rating is! Map<String, dynamic>) {
      throw Exception(
        'Rating information was not received.',
      );
    }

    return Rating.fromJson(rating);
  }

  // Retrieve the data object from an API response.
  static Map<String, dynamic> _getResponseData(
    http.Response response,
  ) {
    final result = _handleResponse(response);
    final data = result['data'];

    if (data is! Map<String, dynamic>) {
      throw Exception('Invalid rating response.');
    }

    return data;
  }

  // Handle successful and unsuccessful API responses.
  static Map<String, dynamic> _handleResponse(
    http.Response response,
  ) {
    dynamic decoded;

    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw Exception(
        'The server returned an invalid response '
        '(${response.statusCode}).',
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw Exception('Invalid server response.');
    }

    if (response.statusCode >= 200 &&
        response.statusCode < 300 &&
        decoded['success'] == true) {
      return decoded;
    }

    final message = decoded['message'];

    throw Exception(
      message is String && message.isNotEmpty
          ? message
          : 'Rating request failed '
              '(${response.statusCode}).',
    );
  }
}
