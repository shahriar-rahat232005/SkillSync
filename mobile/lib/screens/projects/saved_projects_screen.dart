import 'package:flutter/material.dart';

import '../../models/project.dart';
import '../../services/bookmark_service.dart';
import 'project_details_screen.dart';

class SavedProjectsScreen extends StatefulWidget {
  const SavedProjectsScreen({super.key});

  @override
  State<SavedProjectsScreen> createState() => _SavedProjectsScreenState();
}

class _SavedProjectsScreenState extends State<SavedProjectsScreen> {
  static const primaryColor = Color(0xFF3157D5);
  static const textColor = Color(0xFF172033);
  static const mutedColor = Color(0xFF687386);

  List<Project> _projects = [];
  final Set<String> _removingIds = {};
  bool _isLoading = true;
  String? _errorMessage;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _loadProjects();
  }

  Future<void> _loadProjects() async {
    if (_removingIds.isNotEmpty) return;
    final requestId = ++_requestId;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final projects = await BookmarkService.getBookmarkedProjects();
      if (!mounted || requestId != _requestId) return;
      setState(() => _projects = projects);
    } catch (error) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _errorMessage = error.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted && requestId == _requestId) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _removeBookmark(Project project) async {
    if (_isLoading || _removingIds.contains(project.id)) return;
    setState(() => _removingIds.add(project.id));
    try {
      await BookmarkService.removeBookmark(project.id);
      if (!mounted) return;
      setState(() => _projects.removeWhere((item) => item.id == project.id));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Project removed from saved projects.'),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _removingIds.remove(project.id));
      }
    }
  }

  Future<void> _openProjectDetails(Project project) async {
    if (_isLoading || _removingIds.isNotEmpty) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProjectDetailsScreen(project: project),
      ),
    );
    if (mounted) await _loadProjects();
  }

  String _formatCategory(String category) {
    return category.toLowerCase().split('_')
        .where((word) => word.isNotEmpty)
        .map((word) => word[0].toUpperCase() + word.substring(1))
        .join(' ');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),
      appBar: AppBar(
        title: const Text('Saved Projects', style: TextStyle(
          fontWeight: FontWeight.bold, color: textColor,
        )),
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
      ),
      body: _buildContent(),
    );
  }

  Widget _buildContent() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_errorMessage != null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.redAccent),
              const SizedBox(height: 12),
              const Text('Could not load saved projects', style: TextStyle(
                fontSize: 18, fontWeight: FontWeight.bold,
              )),
              const SizedBox(height: 8),
              Text(_errorMessage!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              ElevatedButton(onPressed: _loadProjects, child: const Text('Try Again')),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _loadProjects,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Text('${_projects.length} saved ${_projects.length == 1 ? 'project' : 'projects'}',
            style: const TextStyle(color: mutedColor, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 14),
          if (_projects.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 60, horizontal: 16),
              child: Column(
                children: [
                  Icon(Icons.bookmark_border, size: 60, color: mutedColor),
                  SizedBox(height: 12),
                  Text('No saved projects yet', style: TextStyle(
                    fontSize: 18, fontWeight: FontWeight.bold, color: textColor,
                  )),
                  SizedBox(height: 8),
                  Text('Save projects from Discover Projects to find them here later.',
                    textAlign: TextAlign.center, style: TextStyle(color: mutedColor),
                  ),
                ],
              ),
            ),
          ..._projects.map((project) => _buildProjectCard(
            project, primaryColor, textColor, mutedColor,
          )),
        ],
      ),
    );
  }

  Widget _buildProjectCard(
    Project project,
    Color primaryColor,
    Color textColor,
    Color mutedColor,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _openProjectDetails(project),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFFE9ECF2),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _formatCategory(project.category),
                        style: TextStyle(
                          color: primaryColor,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: project.status == 'OPEN'
                             ? const Color(0xFFEAF7EF)
                             : const Color(0xFFF0F2F5),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        project.status,
                        style: TextStyle(
                          color: project.status == 'OPEN'
                              ? const Color(0xFF21864B)
                              : mutedColor,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    if (_removingIds.contains(project.id))
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    else
                      IconButton(
                        onPressed: _isLoading ? null : () => _removeBookmark(project),
                        tooltip: 'Remove bookmark',
                        icon: Icon(Icons.bookmark, color: primaryColor),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  project.title,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  project.description,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: mutedColor,
                  ),
                ),
                const SizedBox(height: 14),

                // Required skills.
                if (project.requiredSkills.isNotEmpty) ...[
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: project.requiredSkills.map((skill) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0F3FF),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          skill.skillName,
                          style: TextStyle(
                            fontSize: 11,
                            color: primaryColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                ],

                const Divider(height: 1),
                const SizedBox(height: 12),

                // Project owner and team size.
                Row(
                  children: [
                    Icon(
                      Icons.person_outline,
                      size: 17,
                      color: mutedColor,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        project.owner?.fullName ?? 'Project Owner',
                        style: TextStyle(
                          fontSize: 12,
                          color: mutedColor,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Icon(
                      Icons.groups_outlined,
                      size: 17,
                      color: mutedColor,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Team: ${project.teamSize}',
                      style: TextStyle(
                        fontSize: 12,
                        color: mutedColor,
                      ),
                    ),
                  ],
                ),

                // Project location.
                if (project.location != null &&
                    project.location!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        Icons.location_on_outlined,
                        size: 16,
                        color: mutedColor,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          project.location!,
                          style: TextStyle(
                            fontSize: 12,
                            color: mutedColor,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
