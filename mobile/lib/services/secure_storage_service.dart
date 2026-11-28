import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'socket_service.dart';

class SecureStorageService {
  SecureStorageService._();

  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  static const String _tokenKey = 'auth_token';

  // Save JWT token securely.
  static Future<void> saveToken(String token) async {
    SocketService.disconnectAll();

    await _storage.write(key: _tokenKey, value: token);
  }

  // Retrieve the saved JWT token.
  static Future<String?> getToken() async {
    return await _storage.read(key: _tokenKey);
  }

  // Disconnect sockets and delete JWT during logout.
  static Future<void> deleteToken() async {
    SocketService.disconnectAll();

    await _storage.delete(key: _tokenKey);
  }

  // Check whether a token exists.
  static Future<bool> hasToken() async {
    final token = await getToken();
    return token != null && token.isNotEmpty;
  }
}
