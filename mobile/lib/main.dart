
import 'package:flutter/material.dart';

import 'app/app.dart';
import 'services/api_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  bool isLoggedIn = false;

  try {
    // Verify the saved JWT with the backend.
    isLoggedIn = await ApiService.verifySession();
  } catch (error) {
    // Keep the saved token if the server is unavailable.
    debugPrint('Session verification failed: $error');
  }

  runApp(
    SkillSyncApp(
      isLoggedIn: isLoggedIn,
    ),
  );
}
