
import 'package:flutter/material.dart';

import 'auth_guard.dart';
import '../screens/auth_welcome_screen.dart';
import '../screens/forgot_password_screen.dart';
import '../screens/home_screen.dart';
import '../screens/login_screen.dart';
import '../screens/profile_screen.dart';
import '../screens/register_screen.dart';
import '../screens/projects/project_discovery_screen.dart';
import '../screens/projects/saved_projects_screen.dart';

class SkillSyncRoutes {
  SkillSyncRoutes._();

  static const String home = '/';
  static const String register = '/register';
  static const String login = '/login';
  static const String forgotPassword = '/forgot-password';
  static const String emailVerification = '/verify-email';
  static const String authWelcome = '/auth-welcome';
  static const String profile = '/profile';
  static const String projectDiscovery = '/discover-projects';
  static const String savedProjects = '/saved-projects';

  static Map<String, WidgetBuilder> get routes => {
        // Protected route: requires a valid JWT
        // and verified email address.
        home: (context) => const AuthGuard(
              child: HomeScreen(),
            ),

        // Public routes.
        register: (context) => const RegisterScreen(),

        login: (context) => const LoginScreen(),

        forgotPassword: (context) =>
            const ForgotPasswordScreen(),

        // Protected email verification route.
        // AuthGuard retrieves the actual email address
        // and verification status from the backend.
        //
        // Invalid session: LoginScreen.
        // Unverified email: EmailVerificationScreen.
        // Verified email: HomeScreen.
        emailVerification: (context) => const AuthGuard(
              child: HomeScreen(),
            ),

        // Protected route: Account screen.
        authWelcome: (context) => const AuthGuard(
              child: AuthWelcomeScreen(),
            ),

        // Protected route: Profile screen.
        profile: (context) => const AuthGuard(
              child: ProfileScreen(),
            ),

        // Protected route: Project Discovery screen.
        projectDiscovery: (context) => const AuthGuard(
              child: ProjectDiscoveryScreen(),
            ),

        // Protected route: Saved Projects screen.
        savedProjects: (context) => const AuthGuard(
              child: SavedProjectsScreen(),
            ),
      };
}
