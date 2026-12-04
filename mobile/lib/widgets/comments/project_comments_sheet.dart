import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/comment.dart';
import '../../services/api_service.dart';
import '../../services/comment_service.dart';
import '../../services/secure_storage_service.dart';
import '../../services/session_recovery_service.dart';
import '../../services/socket_service.dart';

class ProjectCommentsSheet extends StatefulWidget {
  final String projectId;
  final ValueChanged<int>? onCountChanged;

  const ProjectCommentsSheet({
    super.key,
    required this.projectId,
    this.onCountChanged,
  });

  static Future<void> show(
    BuildContext context, {
    required String projectId,
    ValueChanged<int>? onCountChanged,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => ProjectCommentsSheet(
        projectId: projectId,
        onCountChanged: onCountChanged,
      ),
    );
  }

  @override
  State<ProjectCommentsSheet> createState() => _ProjectCommentsSheetState();
}

class _ProjectCommentsSheetState extends State<ProjectCommentsSheet> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  final List<Comment> _comments = [];
  String? _userId;
  String? _error;
  Comment? _editing;
  int _page = 1;
  int _total = 0;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  bool _saving = false;
  late SocketService _socketService;
  bool _isRecoveringSocket = false;
  bool _socketRetryUsed = false;
  Timer? _refreshTimer;
  bool _refreshPending = false;

  // Create a socket with a session-ended callback tied to this instance.
  SocketService _createSocketService() {
    late final SocketService service;
    String? connectionToken;

    service = SocketService(
      getToken: () async {
        connectionToken = await SecureStorageService.getToken();
        return connectionToken;
      },
      onChanged: _onProjectChanged,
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
        _socketService.setProjects([widget.projectId]),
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

  void _scheduleRefresh() {
    if (!mounted ||
        !_refreshPending ||
        _busy ||
        _editing != null ||
        _controller.text.isNotEmpty ||
        _focusNode.hasFocus) {
      return;
    }
    _refreshTimer?.cancel();
    _refreshTimer = Timer(const Duration(milliseconds: 250), () {
      if (!mounted ||
          !_refreshPending ||
          _busy ||
          _editing != null ||
          _controller.text.isNotEmpty ||
          _focusNode.hasFocus) {
        return;
      }
      _refreshPending = false;
      unawaited(_load());
    });
  }

  void _onProjectChanged(String id, bool likes, bool comments) {
    if (!mounted || id != widget.projectId || !comments) return;
    _refreshPending = true;
    _scheduleRefresh();
  }

  static const _primary = Color(0xFF3157D5);
  static const _muted = Color(0xFF687386);

  bool get _busy => _loading || _loadingMore || _saving;

  @override
  void initState() {
    super.initState();
    _socketService = _createSocketService();
    _controller.addListener(_scheduleRefresh);
    _focusNode.addListener(_scheduleRefresh);
    unawaited(_socketService.setProjects([widget.projectId]));
    _load();
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _socketService.dispose();
    _controller.removeListener(_scheduleRefresh);
    _focusNode.removeListener(_scheduleRefresh);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  String _message(Object error) =>
      error.toString().replaceFirst('Exception: ', '');

  void _notify(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final user = await ApiService.getCurrentUser();
      final userId = user['id'];
      if (userId is! String) {
        throw Exception('Unable to identify the current user.');
      }
      final result = await CommentService.getComments(
        projectId: widget.projectId,
      );
      if (!mounted) return;
      setState(() {
        _userId = userId;
        _comments
          ..clear()
          ..addAll(result.comments);
        _page = result.page;
        _total = result.totalComments;
        _hasMore = result.hasMore;
      });
      widget.onCountChanged?.call(_total);
    } catch (error) {
      if (mounted) setState(() => _error = _message(error));
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        _scheduleRefresh();
      }
    }
  }

  Future<void> _loadMore() async {
    if (_busy || !_hasMore || _error != null) return;
    setState(() => _loadingMore = true);
    try {
      final result = await CommentService.getComments(
        projectId: widget.projectId,
        page: _page + 1,
      );
      if (!mounted) return;
      final ids = _comments.map((c) => c.id).toSet();
      setState(() {
        _comments.addAll(result.comments.where((c) => ids.add(c.id)));
        _page = result.page;
        _total = result.totalComments;
        _hasMore = result.hasMore;
      });
      widget.onCountChanged?.call(_total);
    } catch (error) {
      _notify(_message(error));
    } finally {
      if (mounted) {
        setState(() => _loadingMore = false);
        _scheduleRefresh();
      }
    }
  }

  void _startEdit(Comment comment) {
    if (_busy || comment.userId != _userId) return;
    setState(() {
      _editing = comment;
      _controller.text = comment.content;
      _controller.selection = TextSelection.collapsed(
        offset: _controller.text.length,
      );
    });
    _focusNode.requestFocus();
  }

  void _cancelEdit() {
    setState(() {
      _editing = null;
      _controller.clear();
    });
    _focusNode.unfocus();
    _scheduleRefresh();
  }

  Future<void> _submit() async {
    final content = _controller.text.trim();
    if (_busy ||
        _error != null ||
        _userId == null ||
        content.isEmpty ||
        content.length > 1000) {
      return;
    }
    final editing = _editing;
    setState(() => _saving = true);
    try {
      if (editing == null) {
        await CommentService.createComment(
          projectId: widget.projectId,
          content: content,
        );
      } else {
        await CommentService.updateComment(
          projectId: widget.projectId,
          commentId: editing.id,
          content: content,
        );
      }
      if (!mounted) return;
      _cancelEdit();
      await _load();
    } catch (error) {
      _notify(_message(error));
    } finally {
      if (mounted) {
        setState(() => _saving = false);
        _scheduleRefresh();
      }
    }
  }

  Future<void> _delete(Comment comment) async {
    if (_busy || comment.userId != _userId) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete comment?'),
        content: const Text('This comment will be permanently deleted.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _busy) return;
    setState(() => _saving = true);
    try {
      final total = await CommentService.deleteComment(
        projectId: widget.projectId,
        commentId: comment.id,
      );
      if (!mounted) return;
      if (_editing?.id == comment.id) _cancelEdit();
      setState(() {
        _comments.removeWhere((c) => c.id == comment.id);
        _total = total;
      });
      widget.onCountChanged?.call(total);
      await _load();
    } catch (error) {
      _notify(_message(error));
    } finally {
      if (mounted) {
        setState(() => _saving = false);
        _scheduleRefresh();
      }
    }
  }

  String _formatDate(DateTime date) {
    final local = date.toLocal();
    final now = DateTime.now();
    final difference = now.difference(local);
    if (!difference.isNegative) {
      if (difference.inMinutes < 1) return 'Just now';
      if (difference.inHours < 1) return '${difference.inMinutes} min ago';
      if (difference.inDays < 1) return '${difference.inHours} hr ago';
    }
    return '${local.day}/${local.month}/${local.year}';
  }

  Widget _commentTile(Comment comment) {
    final own = comment.userId == _userId;
    final name = comment.user.fullName.trim();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            backgroundColor: const Color(0xFFF0F3FF),
            foregroundColor: _primary,
            child: Text(
              name.isEmpty
                  ? '?'
                  : String.fromCharCode(name.runes.first).toUpperCase(),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? comment.user.username : name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  '@${comment.user.username} · ${_formatDate(comment.createdAt)}${comment.isEdited ? ' · Edited' : ''}',
                  style: const TextStyle(color: _muted, fontSize: 12),
                ),
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF7F8FC),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(comment.content),
                ),
                if (own)
                  Row(
                    children: [
                      TextButton(
                        onPressed: _busy ? null : () => _startEdit(comment),
                        child: const Text('Edit'),
                      ),
                      TextButton(
                        onPressed: _busy ? null : () => _delete(comment),
                        child: const Text(
                          'Delete',
                          style: TextStyle(color: Colors.red),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              TextButton(
                onPressed: _busy ? null : _load,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () async {
        if (!_busy) await _load();
      },
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: _comments.isEmpty
            ? 1
            : _comments.length + (_hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (_comments.isEmpty) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(
                child: Text(
                  'No comments yet. Be the first to comment!',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          if (index == _comments.length) {
            return Center(
              child: _loadingMore
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: CircularProgressIndicator(),
                    )
                  : TextButton(
                      onPressed: _busy ? null : _loadMore,
                      child: const Text('Load more'),
                    ),
            );
          }
          return _commentTile(_comments[index]);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: FractionallySizedBox(
        heightFactor: 0.88,
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFD5D9E2),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _loading || _error != null
                            ? 'Comments'
                            : 'Comments ($_total)',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _busy ? null : _load,
                      tooltip: 'Refresh comments',
                      icon: const Icon(Icons.refresh),
                    ),
                    IconButton(
                      onPressed: _saving ? null : () => Navigator.pop(context),
                      tooltip: 'Close',
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(child: _buildList()),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_editing != null)
                      Row(
                        children: [
                          const Expanded(child: Text('Editing your comment')),
                          TextButton(
                            onPressed: _busy ? null : _cancelEdit,
                            child: const Text('Cancel'),
                          ),
                        ],
                      ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _controller,
                            focusNode: _focusNode,
                            enabled:
                                !_busy && _error == null && _userId != null,
                            minLines: 1,
                            maxLines: 3,
                            maxLength: 1000,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              hintText: _editing == null
                                  ? 'Write a comment...'
                                  : 'Edit your comment...',
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filled(
                          style: IconButton.styleFrom(
                            backgroundColor: _primary,
                          ),
                          tooltip: _editing == null
                              ? 'Send comment'
                              : 'Save comment',
                          onPressed:
                              _busy ||
                                  _error != null ||
                                  _userId == null ||
                                  _controller.text.trim().isEmpty ||
                                  _controller.text.trim().length > 1000
                              ? null
                              : _submit,
                          icon: _saving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Icon(
                                  _editing == null ? Icons.send : Icons.check,
                                ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
