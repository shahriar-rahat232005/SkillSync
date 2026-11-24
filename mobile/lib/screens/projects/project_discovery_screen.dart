
import 'package:flutter/material.dart';

import '../../models/project.dart';
import '../../services/project_service.dart';
import '../../services/bookmark_service.dart';
import 'project_details_screen.dart';

class ProjectDiscoveryScreen extends StatefulWidget {
  const ProjectDiscoveryScreen({super.key});

  @override
  State<ProjectDiscoveryScreen> createState() =>
      _ProjectDiscoveryScreenState();
}

class _ProjectDiscoveryScreenState extends State<ProjectDiscoveryScreen> {
  final TextEditingController _searchController = TextEditingController();

  List<Project> _projects = [];
  bool _isLoading = true;
  String? _errorMessage;
  String? _selectedCategory;

  String _selectedSkills = '';
  String _selectedLocation = '';

  int _requestId = 0;
  Set<String> _bookmarkedIds = {};
  final Set<String> _updatingBookmarks = {};
  bool _isLoadingBookmarks = true;
  bool _bookmarkStatusError = false;
  int _bookmarkRequestId = 0;

  Future<void> _loadBookmarks() async {
    final requestId = ++_bookmarkRequestId;
    setState(() {
      _isLoadingBookmarks = true;
      _bookmarkStatusError = false;
    });
    try {
      final projects = await BookmarkService.getBookmarkedProjects();
      if (!mounted || requestId != _bookmarkRequestId) return;
      setState(() {
        _bookmarkedIds = projects.map((project) => project.id).toSet();
      });
    } catch (_) {
      if (!mounted || requestId != _bookmarkRequestId) return;
      setState(() => _bookmarkStatusError = true);
    } finally {
      if (mounted && requestId == _bookmarkRequestId) {
        setState(() => _isLoadingBookmarks = false);
      }
    }
  }

  Future<void> _toggleBookmark(Project project) async {
    if (_isLoadingBookmarks || _bookmarkStatusError ||
        _updatingBookmarks.contains(project.id)) {
      return;
    }
    final wasBookmarked = _bookmarkedIds.contains(project.id);
    setState(() => _updatingBookmarks.add(project.id));
    try {
      if (wasBookmarked) {
        await BookmarkService.removeBookmark(project.id);
      } else {
        await BookmarkService.bookmarkProject(project.id);
      }
      if (!mounted) return;
      setState(() {
        if (wasBookmarked) {
          _bookmarkedIds.remove(project.id);
        } else {
          _bookmarkedIds.add(project.id);
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(wasBookmarked
              ? 'Project removed from saved projects.'
              : 'Project saved successfully!'),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _bookmarkStatusError = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _updatingBookmarks.remove(project.id));
      }
    }
  }

  Future<void> _refreshProjects() async {
    await _loadProjects();
    if (mounted && _updatingBookmarks.isEmpty) {
      await _loadBookmarks();
    }
  }

  final List<Map<String, String>> _categories = [
    {'label': 'All', 'value': ''},
    {'label': 'Research', 'value': 'RESEARCH'},
    {'label': 'Programming', 'value': 'PROGRAMMING'},
    {'label': 'Academic', 'value': 'ACADEMIC'},
    {'label': 'Startup', 'value': 'STARTUP'},
    {'label': 'Creative', 'value': 'CREATIVE'},
    {'label': 'Technical', 'value': 'TECHNICAL'},
    {'label': 'Other', 'value': 'OTHER'},
  ];

  @override
  void initState() {
    super.initState();
    _loadProjects();
    _loadBookmarks();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadProjects() async {
    final requestId = ++_requestId;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final skills = _selectedSkills
        .split(',')
        .map((skill) => skill.trim())
        .where((skill) => skill.isNotEmpty)
        .toList();

    try {
      final projects = await ProjectService.getProjects(
        category: _selectedCategory,
        search: _searchController.text.trim(),
        skills: skills,
        location: _selectedLocation,
      );

      if (!mounted || requestId != _requestId) return;

      setState(() {
        _projects = projects;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted || requestId != _requestId) return;

      setState(() {
        _errorMessage = error.toString();
        _isLoading = false;
      });
    }
  }

  void _applySearch() {
    FocusScope.of(context).unfocus();
    _loadProjects();
  }

  void _clearFilters() {
    FocusScope.of(context).unfocus();

    _searchController.clear();

    setState(() {
      _selectedCategory = null;
      _selectedSkills = '';
      _selectedLocation = '';
    });

    _loadProjects();
  }

  Future<void> _openAdvancedFilters() async {
    FocusScope.of(context).unfocus();

    final result = await showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(24),
        ),
      ),
      builder: (context) {
        return _AdvancedFiltersSheet(
          initialSkills: _selectedSkills,
          initialLocation: _selectedLocation,
        );
      },
    );

    if (!mounted || result == null) return;

    setState(() {
      _selectedSkills = result['skills'] ?? '';
      _selectedLocation = result['location'] ?? '';
    });

    _loadProjects();
  }

  int get _activeAdvancedFilterCount {
    int count = 0;

    if (_selectedSkills.isNotEmpty) {
      count++;
    }

    if (_selectedLocation.isNotEmpty) {
      count++;
    }

    return count;
  }

  String _formatCategory(String category) {
    return category
        .toLowerCase()
        .split('_')
        .map((word) =>
            word[0].toUpperCase() + word.substring(1))
        .join(' ');
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF3157D5);
    const textColor = Color(0xFF172033);
    const mutedColor = Color(0xFF687386);

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),
      appBar: AppBar(
        title: const Text(
          'Discover Projects',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: textColor,
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
      ),
      body: Column(
        children: [
          // Fixed search and filter controls.
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Search field.
                TextField(
                  controller: _searchController,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _applySearch(),
                  decoration: InputDecoration(
                    hintText: 'Search projects...',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: IconButton(
                      onPressed: _applySearch,
                      icon: const Icon(Icons.arrow_forward),
                    ),
                    filled: true,
                    fillColor: const Color(0xFFF3F5F9),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),

                const SizedBox(height: 14),

                // Category filters.
                SizedBox(
                  height: 40,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _categories.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final category = _categories[index];
                      final value = category['value']!;
                      final isSelected =
                          (_selectedCategory ?? '') == value;

                      return ChoiceChip(
                        label: Text(category['label']!),
                        selected: isSelected,
                        selectedColor: primaryColor,
                        backgroundColor: const Color(0xFFF3F5F9),
                        labelStyle: TextStyle(
                          color: isSelected
                              ? Colors.white
                              : textColor,
                          fontWeight: FontWeight.w600,
                        ),
                        onSelected: (_) {
                          FocusScope.of(context).unfocus();

                          setState(() {
                            _selectedCategory =
                                value.isEmpty ? null : value;
                          });

                          _loadProjects();
                        },
                      );
                    },
                  ),
                ),

                const SizedBox(height: 12),

                // Advanced filter controls.
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _openAdvancedFilters,
                        icon: const Icon(Icons.tune, size: 19),
                        label: Text(
                          _activeAdvancedFilterCount > 0
                              ? 'Advanced Filters '
                                  '($_activeAdvancedFilterCount)'
                              : 'Advanced Filters',
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: primaryColor,
                          padding: const EdgeInsets.symmetric(
                            vertical: 12,
                          ),
                          side: const BorderSide(
                            color: primaryColor,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    TextButton(
                      onPressed: _clearFilters,
                      child: const Text(
                        'Clear Filters',
                        style: TextStyle(
                          color: mutedColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Project results.
          Expanded(
            child: _buildProjectContent(
              primaryColor,
              textColor,
              mutedColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProjectContent(
    Color primaryColor,
    Color textColor,
    Color mutedColor,
  ) {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline,
                size: 48,
                color: Colors.redAccent,
              ),
              const SizedBox(height: 12),
              const Text(
                'Could not load projects',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _loadProjects,
                child: const Text('Try Again'),
              ),
            ],
          ),
        ),
      );
    }

    if (_projects.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.folder_open_outlined,
                size: 60,
                color: Colors.grey.shade400,
              ),
              const SizedBox(height: 12),
              const Text(
                'No projects found',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Try another search or change your filters.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: _clearFilters,
                child: const Text('Clear Filters'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _refreshProjects,
      child: ListView.builder(
        keyboardDismissBehavior:
            ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: _projects.length,
        itemBuilder: (context, index) {
          final project = _projects[index];

          return _buildProjectCard(
            project,
            primaryColor,
            textColor,
            mutedColor,
          );
        },
      ),
    );
  }

  Future<void> _openProjectDetails(Project project) async {
    if (_updatingBookmarks.isNotEmpty) return;
    final deleted = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ProjectDetailsScreen(
          project: project,
        ),
      ),
    );
    if (!mounted) return;
    if (deleted == true) {
      await _loadProjects();
    }
    if (mounted) await _loadBookmarks();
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
                        color: const Color(0xFFEAF7EF),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        project.status,
                        style: const TextStyle(
                          color: Color(0xFF21864B),
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    if (_isLoadingBookmarks ||
                        _updatingBookmarks.contains(project.id))
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: primaryColor,
                          ),
                        ),
                      )
                    else if (_bookmarkStatusError)
                      IconButton(
                        onPressed: _updatingBookmarks.isEmpty
                            ? _loadBookmarks : null,
                        tooltip: 'Retry bookmark status',
                        icon: Icon(Icons.refresh, color: primaryColor),
                      )
                    else
                      IconButton(
                        onPressed: () => _toggleBookmark(project),
                        tooltip: _bookmarkedIds.contains(project.id)
                            ? 'Remove bookmark' : 'Save project',
                        icon: Icon(
                          _bookmarkedIds.contains(project.id)
                              ? Icons.bookmark : Icons.bookmark_border,
                          color: primaryColor,
                        ),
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

// Advanced filters bottom sheet.
class _AdvancedFiltersSheet extends StatefulWidget {
  final String initialSkills;
  final String initialLocation;

  const _AdvancedFiltersSheet({
    required this.initialSkills,
    required this.initialLocation,
  });

  @override
  State<_AdvancedFiltersSheet> createState() =>
      _AdvancedFiltersSheetState();
}

class _AdvancedFiltersSheetState
    extends State<_AdvancedFiltersSheet> {
  late final TextEditingController _skillsController;
  late final TextEditingController _locationController;

  @override
  void initState() {
    super.initState();

    _skillsController = TextEditingController(
      text: widget.initialSkills,
    );

    _locationController = TextEditingController(
      text: widget.initialLocation,
    );
  }

  @override
  void dispose() {
    _skillsController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  void _applyFilters() {
    FocusScope.of(context).unfocus();

    Navigator.pop(context, {
      'skills': _skillsController.text.trim(),
      'location': _locationController.text.trim(),
    });
  }

  void _clearAdvancedFilters() {
    _skillsController.clear();
    _locationController.clear();

    _applyFilters();
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF3157D5);
    const textColor = Color(0xFF172033);
    const mutedColor = Color(0xFF687386);

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Bottom sheet handle.
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD5D9E2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // Header.
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Advanced Filters',
                      style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.bold,
                        color: textColor,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),

              const SizedBox(height: 16),

              // Required skills.
              const Text(
                'Required Skills',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: textColor,
                ),
              ),

              const SizedBox(height: 8),

              TextField(
                controller: _skillsController,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  hintText: 'Flutter, Firebase, Python',
                  prefixIcon: const Icon(Icons.code),
                  filled: true,
                  fillColor: const Color(0xFFF3F5F9),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),

              const SizedBox(height: 8),

              const Text(
                'Separate multiple skills with commas. '
                'Projects matching any entered skill will appear.',
                style: TextStyle(
                  fontSize: 12,
                  color: mutedColor,
                  height: 1.5,
                ),
              ),

              const SizedBox(height: 20),

              // Location.
              const Text(
                'Location',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: textColor,
                ),
              ),

              const SizedBox(height: 8),

              TextField(
                controller: _locationController,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _applyFilters(),
                decoration: InputDecoration(
                  hintText: 'e.g. Chittagong',
                  prefixIcon: const Icon(
                    Icons.location_on_outlined,
                  ),
                  filled: true,
                  fillColor: const Color(0xFFF3F5F9),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),

              const SizedBox(height: 24),

              // Apply filters.
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _applyFilters,
                  icon: const Icon(Icons.search),
                  label: const Text('Apply Filters'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      vertical: 15,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 8),

              // Clear advanced filters.
              Center(
                child: TextButton(
                  onPressed: _clearAdvancedFilters,
                  child: const Text(
                    'Clear Advanced Filters',
                    style: TextStyle(
                      color: primaryColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
