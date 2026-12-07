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
import '../screens/projects/project_details_screen.dart';
import '../screens/ai/ai_assistant_screen.dart';
import '../screens/ai/recommended_projects_screen.dart';
import '../services/project_service.dart';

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

  // AI routes.
  static const String aiAssistant = '/ai-assistant';
  static const String recommendedProjects = '/recommended-projects';

  static Future<void> _openRecommendedProject(
    BuildContext context,
    String projectId,
  ) async {
    try {
      final project = await ProjectService.getProjectById(projectId);

      if (!context.mounted) return;

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ProjectDetailsScreen(project: project),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
    }
  }

  static Map<String, WidgetBuilder> get routes => {
    // Protected Home route.
    home: (context) => const AuthGuard(child: HomeScreen()),

    // Public routes.
    register: (context) => const RegisterScreen(),

    login: (context) => const LoginScreen(),

    forgotPassword: (context) => const ForgotPasswordScreen(),

    // Protected email verification route.
    emailVerification: (context) => const AuthGuard(child: HomeScreen()),

    // Protected Account route.
    authWelcome: (context) => const AuthGuard(child: AuthWelcomeScreen()),

    // Protected Profile route.
    profile: (context) => const AuthGuard(child: ProfileScreen()),

    // Protected Project Discovery route.
    projectDiscovery: (context) =>
        const AuthGuard(child: ProjectDiscoveryScreen()),

    // Protected Saved Projects route.
    savedProjects: (context) => const AuthGuard(child: SavedProjectsScreen()),

    // Protected Generative AI Assistant route.
    aiAssistant: (context) => const AuthGuard(child: AiAssistantScreen()),

    // Protected Personalized Recommendations route.
    recommendedProjects: (context) => AuthGuard(
      child: RecommendedProjectsScreen(
        onOpenProject: (routeContext, projectId) {
          _openRecommendedProject(routeContext, projectId);
        },
      ),
    ),
  };
}
