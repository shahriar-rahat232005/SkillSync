
import 'package:flutter/material.dart';

import '../screens/auth_welcome_screen.dart';
import '../screens/forgot_password_screen.dart';
import '../screens/home_screen.dart';
import '../screens/login_screen.dart';
import '../screens/register_screen.dart';

class SkillSyncRoutes {
  SkillSyncRoutes._();

  static const String home = '/';
  static const String register = '/register';
  static const String login = '/login';
  static const String forgotPassword = '/forgot-password';
  static const String authWelcome = '/auth-welcome';

  static Map<String, WidgetBuilder> get routes => {
        home: (context) => const HomeScreen(),
        register: (context) => const RegisterScreen(),
        login: (context) => const LoginScreen(),
        forgotPassword: (context) =>
            const ForgotPasswordScreen(),
        authWelcome: (context) =>
            const AuthWelcomeScreen(),
      };
}
