
import 'package:flutter/material.dart';

import '../screens/home_screen.dart';
import '../screens/login_screen.dart';
import '../screens/register_screen.dart';

class SkillSyncRoutes {
  SkillSyncRoutes._();

  static const String home = '/';
  static const String register = '/register';
  static const String login = '/login';

  static Map<String, WidgetBuilder> get routes => {
        home: (context) => const HomeScreen(),
        register: (context) => const RegisterScreen(),
        login: (context) => const LoginScreen(),
      };
}


