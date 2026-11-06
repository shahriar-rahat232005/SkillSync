
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'secure_storage_service.dart';

class ApiService {
  // Android emulator uses 10.0.2.2 to access
  // the host computer's localhost.
  static const String _baseUrl = 'http://10.0.2.2:3000/api';

  // Generate headers for authenticated API requests.
  static Future<Map<String, String>> getAuthHeaders() async {
    final token = await SecureStorageService.getToken();

    if (token == null || token.isEmpty) {
      throw Exception('You are not logged in. Please sign in.');
    }

    return {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  // Verify whether the saved JWT token is valid.
  static Future<bool> verifySession() async {
    final token = await SecureStorageService.getToken();

    if (token == null || token.isEmpty) {
      return false;
    }

    final response = await http.get(
      Uri.parse('$_baseUrl/auth/me'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode == 200) {
      return true;
    }

    if (response.statusCode == 401) {
      await SecureStorageService.deleteToken();
      return false;
    }

    throw Exception(
      'Unable to verify session. Server returned ${response.statusCode}.',
    );
  }

  // Retrieve the currently authenticated user's profile.
  static Future<Map<String, dynamic>> getCurrentUser() async {
    final response = await http.get(
      Uri.parse('$_baseUrl/auth/me'),
      headers: await getAuthHeaders(),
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
  }) async {
    final response = await http.patch(
      Uri.parse('$_baseUrl/auth/me'),
      headers: await getAuthHeaders(),
      body: jsonEncode({
        'fullName': fullName,
        'username': username,
        'email': email,
        'phone': phone ?? '',
      }),
    );

    final data = _handleResponse(response);
    final responseData = data['data'];

    if (responseData is! Map<String, dynamic>) {
      throw Exception('Invalid profile update response.');
    }

    final user = responseData['user'];

    if (user is! Map<String, dynamic>) {
      throw Exception('Updated user information was not received.');
    }

    return user;
  }

  // Change the currently authenticated user's password.
  static Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final response = await http.patch(
      Uri.parse('$_baseUrl/auth/change-password'),
      headers: await getAuthHeaders(),
      body: jsonEncode({
        'currentPassword': currentPassword,
        'newPassword': newPassword,
      }),
    );

    _handleResponse(response);
  }

  // User registration.
  static Future<Map<String, dynamic>> register({
    required String fullName,
    required String username,
    required String email,
    required String password,
    String? phone,
  }) async {
    final response = await http.post(
      Uri.parse('$_baseUrl/auth/register'),
      headers: {
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'fullName': fullName,
        'username': username,
        'email': email,
        'password': password,
        'phone': phone,
      }),
    );

    return _handleResponse(response);
  }

  // User login.
  static Future<Map<String, dynamic>> login({
    required String identifier,
    required String password,
  }) async {
    final response = await http.post(
      Uri.parse('$_baseUrl/auth/login'),
      headers: {
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'identifier': identifier,
        'password': password,
      }),
    );

    final data = _handleResponse(response);

    final responseData = data['data'];

    if (responseData is! Map<String, dynamic>) {
      throw Exception('Invalid login response from server.');
    }

    final token = responseData['token'];

    if (token is! String || token.isEmpty) {
      throw Exception('Authentication token was not received.');
    }

    await SecureStorageService.saveToken(token);

    return data;
  }

    // Request a password-reset code.
  static Future<void> requestPasswordReset({
    required String email,
  }) async {
    final response = await http.post(
      Uri.parse('$_baseUrl/auth/forgot-password'),
      headers: {
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'email': email.trim(),
      }),
    );

    _handleResponse(response);
  }

  // Verify the password-reset code.
  static Future<void> verifyPasswordResetCode({
    required String email,
    required String resetCode,
  }) async {
    final response = await http.post(
      Uri.parse('$_baseUrl/auth/verify-reset-code'),
      headers: {
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'email': email.trim(),
        'resetCode': resetCode.trim(),
      }),
    );

    _handleResponse(response);
  }

  // Reset the password using the verified reset code.
  static Future<void> resetPassword({
    required String email,
    required String resetCode,
    required String newPassword,
  }) async {
    final response = await http.post(
      Uri.parse('$_baseUrl/auth/reset-password'),
      headers: {
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'email': email.trim(),
        'resetCode': resetCode.trim(),
        'newPassword': newPassword,
      }),
    );

    _handleResponse(response);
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
