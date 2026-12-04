import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/project.dart';
import '../../models/like.dart';
import '../../services/like_service.dart';
import '../../services/socket_service.dart';
import '../../services/session_recovery_service.dart';
import '../../services/secure_storage_service.dart';
import '../../services/comment_service.dart';
import '../../widgets/comments/project_comments_sheet.dart';
import '../../services/project_service.dart';
import '../../services/bookmark_service.dart';
import 'project_details_screen.dart';

class ProjectDiscoveryScreen extends StatefulWidget {
  const ProjectDiscoveryScreen({super.key});

  @override
  State<ProjectDiscoveryScreen> createState() => _ProjectDiscoveryScreenState();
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

  final Map<String, LikeStatus> _likeStatuses = {};
  final Set<String> _loadingLikes = {};
  final Set<String> _updatingLikes = {};
  final Set<String> _likeErrors = {};

  final Map<String, int> _commentCounts = {};
  final Map<String, int> _commentRequests = {};
  final Set<String> _loadingComments = {};
  final Set<String> _commentErrors = {};
  bool _commentsSheetOpen = false;

  late SocketService _socketService;
  bool _isRecoveringSocket = false;
  bool _socketRetryUsed = false;
  final Set<String> _pendingLikes = {};
  final Set<String> _pendingComments = {};
  Timer? _refreshTimer;

  // Create a socket with a session-ended callback tied to this instance.
  SocketService _createSocketService() {
    late final SocketService service;
    String? connectionToken;

    service = SocketService(
      getToken: () async {
        connectionToken = await SecureStorageService.getToken();
        return connectionToken;
      },
      onChanged: _onSocketChanged,
      onSessionEnded: (code, message) {
        if (!mounted || !identical(_socketService, service)) return;
        unawaited(_recoverSocketSession(service, connectionToken, code, message));
      },
    );

    return service;
  }

  // Recheck REST authentication before attempting a bounded socket retry.
  Future<void> _recoverSocketSession(
    SocketService source,
    String? connectionToken,
    String code,
    String message,
  ) async {
    if (!mounted || _isRecoveringSocket) return;
    _isRecoveringSocket = true;

    try {
      final currentToken = await SecureStorageService.getToken();
      if (!mounted || !identical(_socketService, source)) return;
      // Ignore delayed events from a previous account or token.
      if (currentToken != connectionToken) return;

      final result = await SessionRecoveryService.recover(
        context: context,
        code: code,
        message: message,
      );

      if (!mounted || !identical(_socketService, source)) return;
      if (result != SessionRecoveryResult.sessionValid ||
          _socketRetryUsed) {
        return;
      }

      final latestToken = await SecureStorageService.getToken();
      if (!mounted || !identical(_socketService, source)) {
        return;
      }
      if (latestToken == null || latestToken.trim().isEmpty ||
          latestToken != connectionToken) {
        return;
      }

      // Retry only once during this screen's lifetime. A subsequent
      // rejection still triggers session recovery, but not another retry.
      _socketRetryUsed = true;
      source.dispose();
      _socketService = _createSocketService();
      // Release the recovery guard before starting the replacement socket.
      _isRecoveringSocket = false;
      unawaited(
        _socketService.setProjects(_projects.map((project) => project.id)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to recover the real-time connection.'),
        ),
      );
    } finally {
      _isRecoveringSocket = false;
    }
  }

  void _onSocketChanged(String id, bool likes, bool comments) {
    if (!mounted || !_projects.any((project) => project.id == id)) return;
    if (likes) _pendingLikes.add(id);
    if (comments) _pendingComments.add(id);
    _scheduleSocketRefresh();
  }

  void _scheduleSocketRefresh() {
    if (!mounted || _refreshTimer != null) return;
    _refreshTimer = Timer(const Duration(milliseconds: 250), () {
      _refreshTimer = null;
      if (!mounted) return;
      final visible = _projects.map((project) => project.id).toSet();
      _pendingLikes.retainAll(visible);
      _pendingComments.retainAll(visible);
      final likes = _pendingLikes
          .where(
            (id) => !_loadingLikes.contains(id) && !_updatingLikes.contains(id),
          )
          .toList();
      final comments = _pendingComments
          .where((id) => !_loadingComments.contains(id))
          .toList();
      _pendingLikes.removeAll(likes);
      _pendingComments.removeAll(comments);
      for (final id in likes) {
        unawaited(_loadLikeStatus(id));
      }
      for (final id in comments) {
        unawaited(_loadCommentCount(id));
      }
      if (_pendingLikes.isNotEmpty || _pendingComments.isNotEmpty) {
        _scheduleSocketRefresh();
      }
    });
  }

  Future<void> _loadCommentCount(String id) async {
    if (!mounted) return;
    final request = (_commentRequests[id] ?? 0) + 1;
    _commentRequests[id] = request;
    setState(() {
      _loadingComments.add(id);
      _commentErrors.remove(id);
    });
    try {
      final result = await CommentService.getComments(projectId: id, limit: 1);
      if (!mounted || _commentRequests[id] != request) return;
      setState(() => _commentCounts[id] = result.totalComments);
    } catch (_) {
      if (!mounted || _commentRequests[id] != request) return;
      setState(() => _commentErrors.add(id));
    } finally {
      if (mounted && _commentRequests[id] == request) {
        setState(() => _loadingComments.remove(id));
      }
    }
  }

  Future<void> _loadProjectComments(
    List<Project> projects,
    int requestId,
  ) async {
    for (var i = 0; i < projects.length; i += 4) {
      if (!mounted || requestId != _requestId) return;
      await Future.wait(
        projects
            .skip(i)
            .take(4)
            .map((project) => _loadCommentCount(project.id)),
      );
    }
  }

  Future<void> _openComments(Project project) async {
    if (!mounted || _commentsSheetOpen) return;
    final id = project.id;
    FocusScope.of(context).unfocus();
    setState(() => _commentsSheetOpen = true);
    try {
      await ProjectCommentsSheet.show(
        context,
        projectId: id,
        onCountChanged: (count) {
          if (!mounted) return;
          setState(() {
            _commentRequests[id] = (_commentRequests[id] ?? 0) + 1;
            _commentCounts[id] = count;
            _loadingComments.remove(id);
            _commentErrors.remove(id);
          });
          _onSocketChanged(id, false, true);
        },
      );
    } finally {
      if (mounted) {
        setState(() => _commentsSheetOpen = false);
        await _loadCommentCount(id);
      }
    }
  }

  Widget _buildCommentButton(Project project) {
    final id = project.id;
    final count = _commentCounts[id];
    final loading = _loadingComments.contains(id);
    final failed = _commentErrors.contains(id);
    return OutlinedButton.icon(
      onPressed: _commentsSheetOpen ? null : () => _openComments(project),
      icon: loading
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.chat_bubble_outline, size: 20),
      label: Text(
        failed || count == null
            ? 'Comments'
            : '$count ${count == 1 ? 'Comment' : 'Comments'}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      style: OutlinedButton.styleFrom(
        foregroundColor: const Color(0xFF687386),
        backgroundColor: const Color(0xFFF7F8FC),
        side: const BorderSide(color: Color(0xFFE9ECF2)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      ),
    );
  }

  Future<void> _loadLikeStatus(String projectId) async {
    if (!mounted ||
        _loadingLikes.contains(projectId) ||
        _updatingLikes.contains(projectId)) {
      return;
    }
    setState(() {
      _loadingLikes.add(projectId);
      _likeErrors.remove(projectId);
    });
    try {
      final status = await LikeService.getLikeStatus(projectId);
      if (!mounted) return;
      setState(() => _likeStatuses[projectId] = status);
    } catch (_) {
      if (!mounted) return;
      setState(() => _likeErrors.add(projectId));
    } finally {
      if (mounted) setState(() => _loadingLikes.remove(projectId));
    }
  }

  Future<void> _loadProjectLikes(List<Project> projects) async {
    // Limit concurrent requests to four at a time.
    for (var i = 0; i < projects.length; i += 4) {
      if (!mounted) return;
      await Future.wait(
        projects.skip(i).take(4).map((project) => _loadLikeStatus(project.id)),
      );
    }
  }

  Future<void> _toggleLike(Project project) async {
    final id = project.id;
    final status = _likeStatuses[id];
    if (status == null ||
        _loadingLikes.contains(id) ||
        _updatingLikes.contains(id) ||
        _likeErrors.contains(id)) {
      return;
    }
    setState(() => _updatingLikes.add(id));
    try {
      final updated = status.isLiked
          ? await LikeService.unlikeProject(id)
          : await LikeService.likeProject(id);
      if (!mounted) return;
      setState(() => _likeStatuses[id] = updated);
    } catch (error) {
      if (!mounted) return;
      setState(() => _likeErrors.add(id));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _updatingLikes.remove(id));
    }
  }

  Widget _buildLikeButton(Project project) {
    final id = project.id;
    final status = _likeStatuses[id];
    final loading = _loadingLikes.contains(id) || _updatingLikes.contains(id);
    final failed = _likeErrors.contains(id);
    final liked = status?.isLiked ?? false;
    final color = liked ? Colors.redAccent : const Color(0xFF687386);
    final count = status?.totalLikes;
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: loading
            ? null
            : failed
            ? () => _loadLikeStatus(id)
            : status == null
            ? null
            : () => _toggleLike(project),
        icon: loading || (status == null && !failed)
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(
                failed
                    ? Icons.refresh
                    : liked
                    ? Icons.favorite
                    : Icons.favorite_border,
                color: color,
              ),
        label: Text(
          failed
              ? 'Retry likes'
              : count == null
              ? 'Likes...'
              : '$count ${count == 1 ? 'Like' : 'Likes'}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          backgroundColor: liked
              ? const Color(0xFFFFF0F2)
              : const Color(0xFFF7F8FC),
          side: const BorderSide(color: Color(0xFFE9ECF2)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        ),
      ),
    );
  }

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
    if (_isLoadingBookmarks ||
        _bookmarkStatusError ||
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
          content: Text(
            wasBookmarked
                ? 'Project removed from saved projects.'
                : 'Project saved successfully!',
          ),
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
    _socketService = _createSocketService();
    _loadProjects();
    _loadBookmarks();
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _socketService.dispose();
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
      unawaited(
        _socketService.setProjects(projects.map((project) => project.id)),
      );
      await Future.wait([
        _loadProjectLikes(projects),
        _loadProjectComments(projects, requestId),
      ]);
    } catch (error) {
      if (!mounted || requestId != _requestId) return;

      setState(() {
        _errorMessage = error.toString();
        _isLoading = false;
        _projects = [];
      });
      unawaited(_socketService.setProjects(const <String>[]));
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
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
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
        .map((word) => word[0].toUpperCase() + word.substring(1))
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
          style: TextStyle(fontWeight: FontWeight.bold, color: textColor),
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
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final category = _categories[index];
                      final value = category['value']!;
                      final isSelected = (_selectedCategory ?? '') == value;

                      return ChoiceChip(
                        label: Text(category['label']!),
                        selected: isSelected,
                        selectedColor: primaryColor,
                        backgroundColor: const Color(0xFFF3F5F9),
                        labelStyle: TextStyle(
                          color: isSelected ? Colors.white : textColor,
                          fontWeight: FontWeight.w600,
                        ),
                        onSelected: (_) {
                          FocusScope.of(context).unfocus();

                          setState(() {
                            _selectedCategory = value.isEmpty ? null : value;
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
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          side: const BorderSide(color: primaryColor),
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
            child: _buildProjectContent(primaryColor, textColor, mutedColor),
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
      return const Center(child: CircularProgressIndicator());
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
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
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
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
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
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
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
    if (_updatingBookmarks.isNotEmpty ||
        _updatingLikes.isNotEmpty ||
        _loadingLikes.contains(project.id)) {
      return;
    }
    final deleted = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ProjectDetailsScreen(project: project),
      ),
    );
    if (!mounted) return;
    if (deleted == true) {
      await _loadProjects();
    }
    if (mounted) await _loadBookmarks();
    if (mounted && deleted != true) {
      await Future.wait([
        _loadLikeStatus(project.id),
        _loadCommentCount(project.id),
      ]);
    }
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
              border: Border.all(color: const Color(0xFFE9ECF2)),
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
                            ? _loadBookmarks
                            : null,
                        tooltip: 'Retry bookmark status',
                        icon: Icon(Icons.refresh, color: primaryColor),
                      )
                    else
                      IconButton(
                        onPressed: () => _toggleBookmark(project),
                        tooltip: _bookmarkedIds.contains(project.id)
                            ? 'Remove bookmark'
                            : 'Save project',
                        icon: Icon(
                          _bookmarkedIds.contains(project.id)
                              ? Icons.bookmark
                              : Icons.bookmark_border,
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
                    Icon(Icons.person_outline, size: 17, color: mutedColor),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        project.owner?.fullName ?? 'Project Owner',
                        style: TextStyle(fontSize: 12, color: mutedColor),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Icon(Icons.groups_outlined, size: 17, color: mutedColor),
                    const SizedBox(width: 5),
                    Text(
                      'Team: ${project.teamSize}',
                      style: TextStyle(fontSize: 12, color: mutedColor),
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
                          style: TextStyle(fontSize: 12, color: mutedColor),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: _buildLikeButton(project)),
                    const SizedBox(width: 8),
                    Expanded(child: _buildCommentButton(project)),
                  ],
                ),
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
  State<_AdvancedFiltersSheet> createState() => _AdvancedFiltersSheetState();
}

class _AdvancedFiltersSheetState extends State<_AdvancedFiltersSheet> {
  late final TextEditingController _skillsController;
  late final TextEditingController _locationController;

  @override
  void initState() {
    super.initState();

    _skillsController = TextEditingController(text: widget.initialSkills);

    _locationController = TextEditingController(text: widget.initialLocation);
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
                style: TextStyle(fontSize: 12, color: mutedColor, height: 1.5),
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
                  prefixIcon: const Icon(Icons.location_on_outlined),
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
                    padding: const EdgeInsets.symmetric(vertical: 15),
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
