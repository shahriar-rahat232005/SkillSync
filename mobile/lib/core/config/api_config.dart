import 'package:flutter/foundation.dart';

class ApiConfig {
  static const String serverUrl = kIsWeb
      ? 'http://localhost:3000'
      : 'http://10.0.2.2:3000';

  static const String baseUrl = '$serverUrl/api';
}
