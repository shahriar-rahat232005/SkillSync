import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'secure_storage_service.dart';

class ApiException implements Exception {
  const ApiException(this.message, {
    this.statusCode,
    this.code,
    this.retryAfterSeconds,
    this.remainingAttempts,
  });

  final String message;
  final int? statusCode;
  final String? code;
  final int? retryAfterSeconds;
  final int? remainingAttempts;

  @override
  String toString() => 'Exception: $message';
}

class ApiService {
  // Android emulator uses 10.0.2.2 to access
  // the host computer's localhost.
  static const String _baseUrl = 'http://10.0.2.2:3000/api';

  // Generate headers for authenticated API requests.
  static Future<Map<String, String>> getAuthHeaders() async {
    final token = await SecureStorageService.getToken();

    if (token == null || token.trim().isEmpty) {
      throw Exception('You are not logged in. Please sign in.');
    }

    return {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  // Verify whether the saved JWT token is valid.
  static Future<bool> verifySession() async {
    return await restoreSession() != null;
  }

  // Restore the saved session and retrieve current user information.
  static Future<Map<String, dynamic>?> restoreSession() async {
    final token = await SecureStorageService.getToken();

    // No saved authentication token.
    if (token == null || token.trim().isEmpty) {
      return null;
    }

    // Retrieve the authenticated user's latest information.
    final response = await _send(
      () async => http.get(
        Uri.parse('$_baseUrl/auth/me'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      ),
      seconds: 15,
    );

    // Invalid or expired authentication token.
    if (response.statusCode == 401) {
      if (await SecureStorageService.getToken() == token) {
        await SecureStorageService.deleteToken();
        return null;
      }
      throw const ApiException('Session changed. Please try again.');
    }

    final data = _handleResponse(response);

    if (data['success'] != true) {
      throw Exception('Unable to restore session.');
    }

    final responseData = data['data'];

    if (responseData is! Map<String, dynamic>) {
      throw Exception('Invalid session response from server.');
    }

    final user = responseData['user'];

    if (user is! Map<String, dynamic>) {
      throw Exception('User information was not received.');
    }

    final userId = user['id'];
    final email = user['email'];
    final isEmailVerified = user['isEmailVerified'];

    // Validate the required session information.
    if (userId is! String ||
        userId.trim().isEmpty ||
        email is! String ||
        email.trim().isEmpty ||
        isEmailVerified is! bool) {
      throw Exception('Invalid session user information.');
    }

    if (await SecureStorageService.getToken() != token) {
      throw const ApiException('Session changed. Please try again.');
    }
    return user;
  }

  // Retrieve the currently authenticated user's profile.
  static Future<Map<String, dynamic>> getCurrentUser() async {
    final response = await _send(
      () async => http.get(
        Uri.parse('$_baseUrl/auth/me'),
        headers: await getAuthHeaders(),
      ),
      seconds: 30,
    );

    final data = _handleResponse(response);
    final responseData = data['data'];

    if (responseData is! Map<String, dynamic>) {
      throw Exception('Invalid profile response from server.');
    }

    final user = responseData['user'];

    if (user is! Map<String, dynamic>) {
      throw Exception('User information was not received.');
    }

    return user;
  }

  // Update the currently authenticated user's profile.
  static Future<Map<String, dynamic>> updateProfile({
    required String fullName,
    required String username,
    required String email,
    String? phone,
    String? currentPassword,
  }) async {
    final response = await _send(
      () async => http.patch(
        Uri.parse('$_baseUrl/auth/me'),
        headers: await getAuthHeaders(),
        body: jsonEncode({
          'fullName': fullName,
          'username': username,
          'email': email,
          'phone': phone ?? '',
          if (currentPassword != null && currentPassword.isNotEmpty)
            'currentPassword': currentPassword,
        }),
      ),
      seconds: 30,
    );

    final data = _handleResponse(response);
    if (data['success'] != true) {
      throw Exception('Unable to update profile.');
    }

    final responseData = data['data'];

    if (responseData is! Map<String, dynamic>) {
      throw Exception('Invalid profile update response.');
    }

    final user = responseData['user'];

    if (user is! Map<String, dynamic>) {
      throw Exception('Updated user information was not received.');
    }

    final updatedEmail = user['email'];
    if (updatedEmail is! String ||
        updatedEmail.trim().isEmpty ||
        user['isEmailVerified'] is! bool ||
        user['isPhoneVerified'] is! bool) {
      throw Exception('Invalid updated user information.');
    }

    return user;
  }

  // Change the currently authenticated user's password.
  static Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final response = await _send(
      () async => http.patch(
        Uri.parse('$_baseUrl/auth/change-password'),
        headers: await getAuthHeaders(),
        body: jsonEncode({
          'currentPassword': currentPassword,
          'newPassword': newPassword,
        }),
      ),
      seconds: 30,
    );

    _handleResponse(response);
  }

  // Check whether a username is available.
  static Future<bool> checkUsernameAvailability({
    required String username,
  }) async {
    final normalizedUsername = username.trim().toLowerCase();

    final uri = Uri.parse(
      '$_baseUrl/auth/check-username',
    ).replace(
      queryParameters: {
        'username': normalizedUsername,
      },
    );

    final response = await _send(
      () async => http.get(
        uri,
        headers: {
          'Accept': 'application/json',
        },
      ),
      seconds: 10,
    );

    final data = _handleResponse(response);

    if (data['success'] != true) {
      throw Exception('Unable to check username availability.');
    }

    final responseData = data['data'];

    if (responseData is! Map<String, dynamic>) {
      throw Exception('Invalid username availability response.');
    }

    final returnedUsername = responseData['username'];
    final available = responseData['available'];

    if (returnedUsername != normalizedUsername ||
        available is! bool) {
      throw Exception('Invalid username availability information.');
    }

    return available;
  }

  // User registration.
  static Future<Map<String, dynamic>> register({
    required String fullName,
    required String username,
    required String email,
    required String password,
    String? phone,
  }) async {
    final normalizedPhone = phone?.trim();

    final response = await _send(
      () async => http.post(
        Uri.parse('$_baseUrl/auth/register'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'fullName': fullName.trim(),
          'username': username.trim().toLowerCase(),
          'email': email.trim().toLowerCase(),
          'password': password,
          if (normalizedPhone != null &&
              normalizedPhone.isNotEmpty)
            'phone': normalizedPhone,
        }),
      ),
      seconds: 30,
    );

    final data = _handleResponse(response);

    if (data['success'] != true) {
      throw Exception('Unable to register account.');
    }

    final responseData = data['data'];

    if (responseData is! Map<String, dynamic>) {
      throw Exception(
        'Invalid registration response from server.',
      );
    }

    final token = responseData['token'];
    final user = responseData['user'];

    if (token is! String || token.trim().isEmpty) {
      throw Exception(
        'Authentication token was not received.',
      );
    }

    if (user is! Map<String, dynamic>) {
      throw Exception(
        'Registered user information was not received.',
      );
    }

    final registeredEmail = user['email'];
    final isEmailVerified = user['isEmailVerified'];

    if (user['id'] is! String ||
        (user['id'] as String).trim().isEmpty ||
        registeredEmail is! String ||
        registeredEmail.trim().isEmpty ||
        isEmailVerified is! bool) {
      throw Exception(
        'Invalid registered user information.',
      );
    }

    // Save the JWT for authenticated email verification.
    await SecureStorageService.saveToken(token);

    return data;
  }

  // User login.
  static Future<Map<String, dynamic>> login({
    required String identifier,
    required String password,
  }) async {
    final response = await _send(
      () async => http.post(
        Uri.parse('$_baseUrl/auth/login'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'identifier': identifier.trim().toLowerCase(),
          'password': password,
        }),
      ),
      seconds: 30,
    );

    final data = _handleResponse(response);

    final responseData = data['data'];

    if (responseData is! Map<String, dynamic>) {
      throw Exception('Invalid login response from server.');
    }

    final token = responseData['token'];

    if (token is! String || token.trim().isEmpty) {
      throw Exception('Authentication token was not received.');
    }

    final user = responseData['user'];
    if (user is! Map<String, dynamic> ||
        user['id'] is! String ||
        (user['id'] as String).trim().isEmpty ||
        user['email'] is! String ||
        (user['email'] as String).trim().isEmpty ||
        user['isEmailVerified'] is! bool) {
      throw const ApiException('Invalid login user information.');
    }

    await SecureStorageService.saveToken(token);

    return data;
  }

  // Request or resend an email verification OTP.
  static Future<Map<String, dynamic>>
      requestEmailVerification() async {
    final response = await _send(
      () async => http.post(
        Uri.parse(
          '$_baseUrl/auth/request-email-verification',
        ),
        headers: await getAuthHeaders(),
        body: jsonEncode(<String, dynamic>{}),
      ),
      seconds: 30,
    );

    final data = _handleResponse(response);

    if (data['success'] != true) {
      throw Exception(
        'Unable to send email verification code.',
      );
    }

    final responseData = data['data'];

    if (responseData is! Map<String, dynamic>) {
      throw Exception(
        'Invalid email verification response.',
      );
    }

    final expiresInSeconds =
        responseData['expiresInSeconds'];

    final resendAfterSeconds =
        responseData['resendAfterSeconds'];

    if (expiresInSeconds is! int ||
        resendAfterSeconds is! int ||
        expiresInSeconds < 0 ||
        resendAfterSeconds < 0) {
      throw Exception(
        'Invalid email verification timing information.',
      );
    }

    return responseData;
  }

  // Verify the submitted email verification OTP.
  static Future<bool> verifyEmail({
    required String code,
  }) async {
    final normalizedCode = code.trim();

    if (!RegExp(r'^[0-9]{6}$')
        .hasMatch(normalizedCode)) {
      throw Exception(
        'Verification code must contain exactly 6 digits.',
      );
    }

    final response = await _send(
      () async => http.post(
        Uri.parse('$_baseUrl/auth/verify-email'),
        headers: await getAuthHeaders(),
        body: jsonEncode({
          'code': normalizedCode,
        }),
      ),
      seconds: 15,
    );

    final data = _handleResponse(response);

    if (data['success'] != true) {
      throw Exception(
        'Unable to verify email address.',
      );
    }

    final responseData = data['data'];

    if (responseData is! Map<String, dynamic>) {
      throw Exception(
        'Invalid email verification response.',
      );
    }

    if (responseData['isEmailVerified'] != true) {
      throw Exception(
        'Email verification was not confirmed.',
      );
    }

    return true;
  }

  // Request a password-reset code.
  static Future<void> requestPasswordReset({
    required String email,
  }) async {
    final response = await _send(
      () async => http.post(
        Uri.parse('$_baseUrl/auth/forgot-password'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'email': email.trim().toLowerCase(),
        }),
      ),
      seconds: 30,
    );

    _handleResponse(response);
  }

  // Verify the password-reset code.
  static Future<void> verifyPasswordResetCode({
    required String email,
    required String resetCode,
  }) async {
    final response = await _send(
      () async => http.post(
        Uri.parse('$_baseUrl/auth/verify-reset-code'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'email': email.trim().toLowerCase(),
          'resetCode': resetCode.trim(),
        }),
      ),
      seconds: 30,
    );

    _handleResponse(response);
  }

  // Reset the password using the verified reset code.
  static Future<void> resetPassword({
    required String email,
    required String resetCode,
    required String newPassword,
  }) async {
    final response = await _send(
      () async => http.post(
        Uri.parse('$_baseUrl/auth/reset-password'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'email': email.trim().toLowerCase(),
          'resetCode': resetCode.trim(),
          'newPassword': newPassword,
        }),
      ),
      seconds: 30,
    );

    _handleResponse(response);
  }

  // Apply a consistent timeout and transport error policy.
  static Future<http.Response> _send(
    Future<http.Response> Function() request, {
    required int seconds,
  }) async {
    try {
      return await request().timeout(Duration(seconds: seconds));
    } on TimeoutException {
      throw const ApiException(
        'Request timed out. Please check your connection and try again.',
      );
    } on http.ClientException {
      throw const ApiException(
        'Unable to connect to the server. Please check your connection.',
      );
    }
  }

  static int? _nonNegativeInt(Object? value) {
    final number = value is int
        ? value
        : value is String
            ? int.tryParse(value)
            : null;
    return number != null && number >= 0 ? number : null;
  }

  // Handle API responses without losing structured error information.
  static Map<String, dynamic> _handleResponse(http.Response response) {
    Map<String, dynamic>? data;
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map<String, dynamic>) {
        data = decoded;
      }
    } on FormatException {
      // Non-JSON responses are handled below.
    }

    final status = response.statusCode;
    if (status >= 200 && status < 300 && data?['success'] == true) {
      return data!;
    }

    final details = data?['data'];
    final metadata = details is Map<String, dynamic>
        ? details
        : <String, dynamic>{};
    final headerRetry = _nonNegativeInt(response.headers['retry-after']);
    final bodyRetry = _nonNegativeInt(metadata['retryAfterSeconds']);
    final retryAfter = headerRetry == null
        ? bodyRetry
        : bodyRetry == null || headerRetry >= bodyRetry
            ? headerRetry
            : bodyRetry;
    final message = data?['message'];
    final code = data?['code'];
    throw ApiException(
      message is String && message.trim().isNotEmpty
          ? message
          : status == 429
              ? 'Too many requests. Please try again later.'
              : status >= 500
                  ? 'Server temporarily unavailable. Please try again later.'
                  : 'Invalid or unsuccessful server response.',
      statusCode: status,
      code: code is String ? code : null,
      retryAfterSeconds: retryAfter,
      remainingAttempts: _nonNegativeInt(metadata['remainingAttempts']),
    );
  }
}
