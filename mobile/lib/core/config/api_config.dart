import 'package:flutter/foundation.dart';

class ApiConfig {
  ApiConfig._();

  // Local development remains the default.
  static const String _localServerUrl = kIsWeb
      ? 'http://localhost:3000'
      : 'http://10.0.2.2:3000';

  // Production builds provide this value using --dart-define.
  static const String serverUrl = String.fromEnvironment(
    'SKILLSYNC_SERVER_URL',
    defaultValue: _localServerUrl,
  );

  static const String baseUrl = '$serverUrl/api';

  static const String graphqlUrl = '$baseUrl/graphql';
}
