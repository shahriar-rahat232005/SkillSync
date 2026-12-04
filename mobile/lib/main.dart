
import 'package:flutter/material.dart';

import 'app/app.dart';
import 'services/secure_storage_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  bool isLoggedIn = false;

  try {
    // Check whether a saved authentication token exists.
    final token = await SecureStorageService.getToken();

    isLoggedIn = token != null && token.trim().isNotEmpty;
  } catch (error) {
    // Handle secure storage access errors.
    debugPrint('Unable to restore saved session.');
  }

  // AuthGuard handles JWT validation and email verification.
  runApp(
    SkillSyncApp(
      isLoggedIn: isLoggedIn,
    ),
  );
}
