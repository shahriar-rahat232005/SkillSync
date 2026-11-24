
import 'package:flutter/material.dart';

import '../core/constants/app_constants.dart';
import 'my_projects/my_projects_screen.dart';
import 'projects/create_project_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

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
      MaterialPageRoute(
        builder: (_) => const CreateProjectScreen(),
      ),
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
            onPressed: () =>
                _showComingSoon(context, 'Notifications'),
            icon: const Icon(Icons.notifications_none_rounded),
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
                style: TextStyle(
                  fontSize: 15,
                  height: 1.6,
                  color: _mutedColor,
                ),
              ),
              const SizedBox(height: 24),

              // Search projects and collaborators.
              TextField(
                readOnly: true,
                onTap: () => _showComingSoon(context, 'Search'),
                decoration: InputDecoration(
                  hintText: 'Search projects, skills, people...',
                  hintStyle: const TextStyle(
                    color: _mutedColor,
                    fontSize: 13,
                  ),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: _mutedColor,
                  ),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: 16,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(
                      color: Color(0xFFE4E8F0),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(
                      color: Color(0xFFE4E8F0),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(
                      color: _primaryColor,
                    ),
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
                  Navigator.pushNamed(
                    context,
                    '/discover-projects',
                  );
                },
              ),
              const SizedBox(height: 14),
              _FeatureCard(
                icon: Icons.people_alt_rounded,
                title: 'Find Collaborators',
                description:
                    'Meet people who share your interests and goals.',
                buttonLabel: 'Find teammates',
                backgroundColor: const Color(0xFF172B4D),
                iconBackgroundColor: Colors.white24,
                onTap: () => _showComingSoon(
                  context,
                  'Partner discovery',
                ),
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
                style: TextStyle(
                  fontSize: 13,
                  color: _mutedColor,
                ),
              ),
              const SizedBox(height: 16),

              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _CategoryChip(
                    icon: Icons.code_rounded,
                    label: 'Programming',
                    onTap: () => _showComingSoon(
                      context,
                      'Programming projects',
                    ),
                  ),
                  _CategoryChip(
                    icon: Icons.science_rounded,
                    label: 'Research',
                    onTap: () => _showComingSoon(
                      context,
                      'Research projects',
                    ),
                  ),
                  _CategoryChip(
                    icon: Icons.phone_android_rounded,
                    label: 'App Development',
                    onTap: () => _showComingSoon(
                      context,
                      'App development projects',
                    ),
                  ),
                  _CategoryChip(
                    icon: Icons.lightbulb_outline_rounded,
                    label: 'Startups',
                    onTap: () => _showComingSoon(
                      context,
                      'Startup projects',
                    ),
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
                          padding: const EdgeInsets.symmetric(
                            vertical: 14,
                          ),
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
            Navigator.pushNamed(
              context,
              '/discover-projects',
            );
            return;
          }

          // Open My Projects.
          if (index == 2) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const MyProjectsScreen(),
              ),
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

          // Other features are not implemented yet.
          final sections = [
            'Home',
            'Discover',
            'My Projects',
            'Create',
            'Messages',
            'Profile',
          ];

          _showComingSoon(context, sections[index]);
        },
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.explore_outlined),
            label: 'Discover',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.folder_outlined),
            label: 'My Projects',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.add_box_outlined),
            label: 'Create',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.chat_bubble_outline_rounded),
            label: 'Messages',
          ),
          BottomNavigationBarItem(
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
              padding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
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
      avatar: Icon(
        icon,
        size: 19,
        color: const Color(0xFF3157D5),
      ),
      label: Text(label),
      onPressed: onTap,
      backgroundColor: Colors.white,
      side: const BorderSide(color: Color(0xFFE4E8F0)),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      labelStyle: const TextStyle(
        color: Color(0xFF172033),
        fontWeight: FontWeight.w500,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 8,
      ),
    );
  }
}
