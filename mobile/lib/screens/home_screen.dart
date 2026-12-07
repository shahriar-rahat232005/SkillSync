import 'dart:async';

import 'package:flutter/material.dart';

import '../core/constants/app_constants.dart';
import '../models/conversation.dart';
import '../models/notification.dart';
import '../services/api_service.dart';
import '../services/chat_service.dart';
import '../services/notification_service.dart';
import '../services/secure_storage_service.dart';
import '../services/session_recovery_service.dart';
import '../services/socket_service.dart';
import 'chat/chat_screen.dart';
import 'chat/conversations_screen.dart';
import 'notifications/notifications_screen.dart';
import 'my_projects/my_projects_screen.dart';
import 'projects/create_project_screen.dart';
import 'projects/project_details_screen.dart';
import 'projects/join_requests_screen.dart';
import 'user_ratings_screen.dart';
import '../services/project_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  SocketService? _socket;
  Timer? _refreshTimer;
  int _messageCount = 0;
  int _notificationCount = 0;
  bool _refreshing = false;
  bool _refreshPending = false;
  bool _opening = false;
  bool _recovering = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startSocket();
    unawaited(_refreshCounts());
  }

  void _startSocket() {
    _socket?.dispose();
    _socket = SocketService(
      getToken: SecureStorageService.getToken,
      onChanged: (_, _, _) {},
      onConnected: _scheduleRefresh,
      onConversationChanged: (_) => _scheduleRefresh(),
      onNewMessage: (_, _) => _scheduleRefresh(),
      onMessagesRead: (_, _, _, _) => _scheduleRefresh(),
      onNewNotification: (_) => _scheduleRefresh(),
      onNotificationChanged: _scheduleRefresh,
      onSessionEnded: _onSessionEnded,
    );
    unawaited(_socket!.connect());
  }

  void _onSessionEnded(String code, String message) {
    if (!mounted || _recovering) return;
    unawaited(_recoverSession(code, message));
  }

  Future<void> _recoverSession(String code, String message) async {
    _recovering = true;
    try {
      final result = await SessionRecoveryService.recover(
        context: context,
        code: code,
        message: message,
      );
      if (!mounted) return;
      if (result == SessionRecoveryResult.sessionValid) {
        // Retry on the next foreground transition or feature opening.
        _socket?.dispose();
        _socket = null;
      }
    } finally {
      _recovering = false;
    }
  }

  void _ensureSocket() {
    if (_recovering) return;
    if (_socket == null) {
      _startSocket();
    } else {
      unawaited(_socket!.connect());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _ensureSocket();
      _scheduleRefresh();
    }
  }

  void _scheduleRefresh() {
    if (!mounted) return;
    _refreshTimer?.cancel();
    _refreshTimer = Timer(const Duration(milliseconds: 250), () {
      unawaited(_refreshCounts());
    });
  }

  Future<void> _refreshCounts() async {
    if (!mounted) return;
    if (_refreshing) {
      _refreshPending = true;
      return;
    }
    _refreshing = true;
    try {
      final counts = await Future.wait<int>([
        ChatService.getUnreadCount(),
        NotificationService.getUnreadCount(),
      ]);
      if (!mounted) return;
      setState(() {
        _messageCount = counts[0];
        _notificationCount = counts[1];
      });
    } catch (error) {
      debugPrint('Unable to refresh unread counts: $error');
    } finally {
      _refreshing = false;
      if (mounted && _refreshPending) {
        _refreshPending = false;
        _scheduleRefresh();
      }
    }
  }

  Future<String> _currentUserId() async {
    final user = await ApiService.getCurrentUser();
    final id = user['id'];
    if (id is! String || id.isEmpty) {
      throw Exception('Unable to identify the current user.');
    }
    return id;
  }

  void _showError(Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
    );
  }

  Future<void> _openChat(
    BuildContext routeContext,
    Conversation conversation,
    String userId,
  ) async {
    if (!routeContext.mounted) return;
    await Navigator.push<void>(
      routeContext,
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          conversation: conversation,
          currentUserId: userId,
          getToken: SecureStorageService.getToken,
          onSessionEnded: _onSessionEnded,
        ),
      ),
    );
  }

  Future<void> _openMessages() async {
    if (_opening) return;
    _opening = true;
    try {
      _ensureSocket();
      final userId = await _currentUserId();
      if (!mounted) return;
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => ConversationsScreen(
            currentUserId: userId,
            getToken: SecureStorageService.getToken,
            onSessionEnded: _onSessionEnded,
            onOpenConversation: (routeContext, conversation) =>
                _openChat(routeContext, conversation, userId),
          ),
        ),
      );
    } catch (error) {
      _showError(error);
    } finally {
      _opening = false;
      _scheduleRefresh();
    }
  }

  Future<void> _openNotificationDestination(
    BuildContext routeContext,
    AppNotification notification,
  ) async {
    final conversationId = notification.conversationId;
    if (notification.type == AppNotificationType.newMessage &&
        conversationId != null) {
      final userId = await _currentUserId();
      final result = await ChatService.getMessages(
        conversationId: conversationId,
        limit: 1,
      );
      if (!routeContext.mounted) return;
      await _openChat(routeContext, result.conversation, userId);
      return;
    }
    if (notification.type == AppNotificationType.newRating) {
      final userId = await _currentUserId();
      if (!routeContext.mounted) return;
      await Navigator.push<void>(
        routeContext,
        MaterialPageRoute(builder: (_) => UserRatingsScreen(userId: userId)),
      );
      return;
    }
    final projectId = notification.projectId;
    if (projectId != null &&
        notification.type != AppNotificationType.newMessage) {
      final project = await ProjectService.getProjectById(projectId);
      if (!routeContext.mounted) return;
      if (notification.type == AppNotificationType.joinRequest) {
        final userId = await _currentUserId();
        if (!routeContext.mounted) return;
        if (project.ownerId == userId) {
          await Navigator.push<void>(
            routeContext,
            MaterialPageRoute(
              builder: (_) => JoinRequestsScreen(
                projectId: project.id,
                projectTitle: project.title,
              ),
            ),
          );
          return;
        }
      }
      await Navigator.push(
        routeContext,
        MaterialPageRoute(
          builder: (_) => ProjectDetailsScreen(project: project),
        ),
      );
      return;
    }
    if (!routeContext.mounted) return;
    await showDialog<void>(
      context: routeContext,
      builder: (dialogContext) => AlertDialog(
        title: Text(notification.title),
        content: Text(notification.content),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _openNotifications() async {
    if (_opening) return;
    _opening = true;
    try {
      _ensureSocket();
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => NotificationsScreen(
            getToken: SecureStorageService.getToken,
            onSessionEnded: _onSessionEnded,
            onOpenNotification: _openNotificationDestination,
          ),
        ),
      );
    } catch (error) {
      _showError(error);
    } finally {
      _opening = false;
      _scheduleRefresh();
    }
  }

  Widget _unreadIcon(IconData icon, int count) {
    return Badge(
      isLabelVisible: count > 0,
      label: Text(count > 99 ? '99+' : '$count'),
      child: Icon(icon),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refreshTimer?.cancel();
    _socket?.dispose();
    super.dispose();
  }

  static const Color _primaryColor = Color(0xFF3157D5);
  static const Color _textColor = Color(0xFF172033);
  static const Color _mutedColor = Color(0xFF687386);

  void _showComingSoon(BuildContext context, String feature) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$feature will be available in a future step.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _openCreateProject(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CreateProjectScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: _primaryColor,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.groups_rounded,
                color: Colors.white,
                size: 24,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              AppConstants.appName,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 22,
                color: _textColor,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Saved Projects',
            onPressed: () {
              Navigator.pushNamed(context, '/saved-projects');
            },
            icon: const Icon(
              Icons.bookmark_outline_rounded,
              color: _primaryColor,
            ),
          ),
          IconButton(
            tooltip: 'Account',
            onPressed: () {
              Navigator.pushNamed(context, '/auth-welcome');
            },
            icon: const Icon(Icons.person_outline_rounded),
          ),
          IconButton(
            tooltip: 'Notifications',
            onPressed: _openNotifications,
            icon: _unreadIcon(
              Icons.notifications_none_rounded,
              _notificationCount,
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'YOUR NEXT BIG IDEA STARTS HERE',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5,
                  color: _primaryColor,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Build something\namazing together.',
                style: TextStyle(
                  fontSize: 32,
                  height: 1.2,
                  fontWeight: FontWeight.bold,
                  color: _textColor,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Find the right people, share your ideas, '
                'and turn your plans into real projects.',
                style: TextStyle(fontSize: 15, height: 1.6, color: _mutedColor),
              ),
              const SizedBox(height: 24),

              // Search projects and collaborators.
              TextField(
                readOnly: true,
                onTap: () => _showComingSoon(context, 'Search'),
                decoration: InputDecoration(
                  hintText: 'Search projects, skills, people...',
                  hintStyle: const TextStyle(color: _mutedColor, fontSize: 13),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: _mutedColor,
                  ),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(vertical: 16),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: Color(0xFFE4E8F0)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: Color(0xFFE4E8F0)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: _primaryColor),
                  ),
                ),
              ),
              const SizedBox(height: 28),

              // Main feature cards.
              const Text(
                'What would you like to do?',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: _textColor,
                ),
              ),
              const SizedBox(height: 16),

              _FeatureCard(
                icon: Icons.rocket_launch_rounded,
                title: 'Discover Projects',
                description:
                    'Explore ideas and find projects that match your skills.',
                buttonLabel: 'Explore projects',
                backgroundColor: const Color(0xFF3157D5),
                iconBackgroundColor: Colors.white24,
                onTap: () {
                  Navigator.pushNamed(context, '/discover-projects');
                },
              ),
              const SizedBox(height: 14),
              _FeatureCard(
                icon: Icons.people_alt_rounded,
                title: 'Find Collaborators',
                description: 'Meet people who share your interests and goals.',
                buttonLabel: 'Find teammates',
                backgroundColor: const Color(0xFF172B4D),
                iconBackgroundColor: Colors.white24,
                onTap: () => _showComingSoon(context, 'Partner discovery'),
              ),
              const SizedBox(height: 14),

              // Personalized project recommendations.
              _FeatureCard(
                icon: Icons.psychology_outlined,
                title: 'Recommended Projects',
                description:
                    'Discover personalized projects based on your skills '
                    'and collaboration activity.',
                buttonLabel: 'View recommendations',
                backgroundColor: const Color(0xFF087F8C),
                iconBackgroundColor: Colors.white24,
                onTap: () {
                  Navigator.pushNamed(context, '/recommended-projects');
                },
              ),
              const SizedBox(height: 14),

              // Generative AI Assistant.
              _FeatureCard(
                icon: Icons.auto_awesome_rounded,
                title: 'SkillSync AI',
                description:
                    'Generate project ideas, improve descriptions, '
                    'discover required skills and plan your projects.',
                buttonLabel: 'Open AI assistant',
                backgroundColor: const Color(0xFF6941C6),
                iconBackgroundColor: Colors.white24,
                onTap: () {
                  Navigator.pushNamed(context, '/ai-assistant');
                },
              ),
              const SizedBox(height: 28),

              // Project categories.
              const Text(
                'Explore your interests',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: _textColor,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Find your community and start collaborating.',
                style: TextStyle(fontSize: 13, color: _mutedColor),
              ),
              const SizedBox(height: 16),

              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _CategoryChip(
                    icon: Icons.code_rounded,
                    label: 'Programming',
                    onTap: () =>
                        _showComingSoon(context, 'Programming projects'),
                  ),
                  _CategoryChip(
                    icon: Icons.science_rounded,
                    label: 'Research',
                    onTap: () => _showComingSoon(context, 'Research projects'),
                  ),
                  _CategoryChip(
                    icon: Icons.phone_android_rounded,
                    label: 'App Development',
                    onTap: () =>
                        _showComingSoon(context, 'App development projects'),
                  ),
                  _CategoryChip(
                    icon: Icons.lightbulb_outline_rounded,
                    label: 'Startups',
                    onTap: () => _showComingSoon(context, 'Startup projects'),
                  ),
                  _CategoryChip(
                    icon: Icons.memory_rounded,
                    label: 'IoT & Engineering',
                    onTap: () => _showComingSoon(
                      context,
                      'IoT and engineering projects',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),

              // Create-project call to action.
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: const Color(0xFFEEF2FF),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.add_circle_outline_rounded,
                      color: _primaryColor,
                      size: 30,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Have an idea?',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: _textColor,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Create a project, explain what you need, '
                      'and find people to build it with you.',
                      style: TextStyle(
                        height: 1.5,
                        fontSize: 13,
                        color: _mutedColor,
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () => _openCreateProject(context),
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Create a project'),
                        style: FilledButton.styleFrom(
                          backgroundColor: _primaryColor,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: 0,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: _primaryColor,
        unselectedItemColor: _mutedColor,
        showUnselectedLabels: true,
        onTap: (index) {
          if (index == 0) return;

          // Open Project Discovery.
          if (index == 1) {
            Navigator.pushNamed(context, '/discover-projects');
            return;
          }

          // Open My Projects.
          if (index == 2) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const MyProjectsScreen()),
            );
            return;
          }

          // Open Create Project.
          if (index == 3) {
            _openCreateProject(context);
            return;
          }

          // Open Profile.
          if (index == 5) {
            Navigator.pushNamed(context, '/profile');
            return;
          }

          if (index == 4) {
            unawaited(_openMessages());
          }
        },
        items: [
          const BottomNavigationBarItem(
            icon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.explore_outlined),
            label: 'Discover',
          ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.folder_outlined),
            label: 'My Projects',
          ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.add_box_outlined),
            label: 'Create',
          ),
          BottomNavigationBarItem(
            icon: _unreadIcon(Icons.chat_bubble_outline_rounded, _messageCount),
            label: 'Messages',
          ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.person_outline_rounded),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.buttonLabel,
    required this.backgroundColor,
    required this.iconBackgroundColor,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final String buttonLabel;
  final Color backgroundColor;
  final Color iconBackgroundColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: iconBackgroundColor,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: Colors.white, size: 27),
          ),
          const SizedBox(height: 18),
          Text(
            title,
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            description,
            style: const TextStyle(
              fontSize: 14,
              height: 1.5,
              color: Colors.white70,
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: Colors.white70),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(buttonLabel),
          ),
        ],
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      avatar: Icon(icon, size: 19, color: const Color(0xFF3157D5)),
      label: Text(label),
      onPressed: onTap,
      backgroundColor: Colors.white,
      side: const BorderSide(color: Color(0xFFE4E8F0)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      labelStyle: const TextStyle(
        color: Color(0xFF172033),
        fontWeight: FontWeight.w500,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    );
  }
}
