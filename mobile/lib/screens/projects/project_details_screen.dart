import 'dart:async';

import 'package:image_picker/image_picker.dart';

import '../../services/media_service.dart';
import '../../services/media_picker_service.dart';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../widgets/maps/project_map.dart';
import '../../widgets/video/project_video_player.dart';

import '../../models/project.dart';
import '../../models/project_attachment.dart';
import '../../models/like.dart';
import '../../services/like_service.dart';
import '../../services/comment_service.dart';
import '../../widgets/comments/project_comments_sheet.dart';
import '../../services/api_service.dart';
import '../../services/socket_service.dart';
import '../../services/session_recovery_service.dart';
import '../../services/secure_storage_service.dart';
import '../../services/project_service.dart';
import '../../services/bookmark_service.dart';
import '../../services/join_request_service.dart';
import 'join_requests_screen.dart';
import 'edit_project_screen.dart';
import 'collaborator_rating_screen.dart';
import '../../services/rating_service.dart';
import '../../models/rating.dart';
import '../../services/chat_service.dart';
import '../chat/chat_screen.dart';
import '../../widgets/moderation/report_dialog.dart';
import '../../widgets/moderation/block_user_dialog.dart';
import '../../services/moderation_service.dart';

class ProjectDetailsScreen extends StatefulWidget {
  final Project project;

  const ProjectDetailsScreen({super.key, required this.project});

  @override
  State<ProjectDetailsScreen> createState() => _ProjectDetailsScreenState();
}

class _ProjectDetailsScreenState extends State<ProjectDetailsScreen> {
  static const Color _primaryColor = Color(0xFF3157D5);
  static const Color _textColor = Color(0xFF172033);
  static const Color _mutedColor = Color(0xFF687386);

  bool _isSubmitting = false;
  bool _isOpeningChat = false;
  String? _currentUserId;
  bool _isDeleting = false;
  bool _isUpdatingStatus = false;
  bool _isOwner = false;
  bool _isCheckingOwner = true;
  bool _isBookmarked = false;
  bool _isCheckingBookmark = true;
  bool _isUpdatingBookmark = false;
  bool _bookmarkStatusError = false;
  LikeStatus? _likeStatus;
  bool _isCheckingLike = true;
  bool _isUpdatingLike = false;
  bool _likeStatusError = false;
  int? _commentCount;
  bool _isCheckingComments = true;
  bool _commentCountError = false;
  bool _isCommentsSheetOpen = false;

  late SocketService _socketService;
  bool _isRecoveringSocket = false;
  bool _socketRetryUsed = false;
  Timer? _refreshTimer;
  bool _pendingLikes = false;
  bool _pendingComments = false;

  bool _mediaBusy = false;
  late Future<List<ProjectAttachment>> _attachments;

  Future<void> _attachmentAction({ProjectAttachment? remove}) async {
    if (!_canManageMedia || _mediaBusy || _isDeleting || _isUpdatingStatus) {
      return;
    }
    setState(() => _mediaBusy = true);
    try {
      if (remove != null) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Delete attachment?'),
            content: Text(remove.fileName),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Delete'),
              ),
            ],
          ),
        );
        if (!mounted || confirmed != true) return;
        await MediaService.deleteAttachment(
          projectId: project.id,
          attachmentId: remove.id,
        );
      } else {
        final media = await MediaPickerService.pickAttachment();
        if (!mounted || media == null) return;
        await MediaService.uploadAttachment(
          projectId: project.id,
          media: media,
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) {
        setState(() {
          _mediaBusy = false;
          _attachments = MediaService.getAttachments(project.id);
        });
      }
    }
  }

  Future<void> _openAttachment(ProjectAttachment attachment) async {
    try {
      await MediaService.openAttachment(attachment);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  Widget _buildAttachments() {
    final busy = _mediaBusy || _isDeleting || _isUpdatingStatus;
    return _DetailsSection(
      title: 'Attachments',
      icon: Icons.attach_file,
      child: FutureBuilder<List<ProjectAttachment>>(
        future: _attachments,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LinearProgressIndicator();
          }
          if (snapshot.hasError) {
            return TextButton.icon(
              onPressed: busy
                  ? null
                  : () => setState(
                      () => _attachments = MediaService.getAttachments(
                        project.id,
                      ),
                    ),
              icon: const Icon(Icons.refresh),
              label: const Text('Retry attachments'),
            );
          }
          final files = snapshot.data ?? [];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (files.isEmpty) const Text('No attachments yet.'),
              for (final file in files)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    file.mimeType == 'application/pdf'
                        ? Icons.picture_as_pdf
                        : Icons.image_outlined,
                  ),
                  title: Text(file.fileName),
                  subtitle: Text('${(file.sizeBytes / 1024).ceil()} KB'),
                  onTap: () => _openAttachment(file),
                  trailing: _canManageMedia
                      ? IconButton(
                          tooltip: 'Delete attachment',
                          onPressed: busy
                              ? null
                              : () => _attachmentAction(remove: file),
                          icon: const Icon(Icons.delete_outline),
                        )
                      : null,
                ),
              if (_canManageMedia)
                OutlinedButton.icon(
                  onPressed: busy || files.length >= 10
                      ? null
                      : () => _attachmentAction(),
                  icon: const Icon(Icons.upload_file),
                  label: Text('Upload attachment (${files.length}/10)'),
                ),
              if (_mediaBusy) const LinearProgressIndicator(),
            ],
          );
        },
      ),
    );
  }

  late Project _project;

  bool get _canManageMedia =>
      _isOwner && (project.status == 'OPEN' || project.status == 'IN_PROGRESS');

  Future<void> _refreshMediaProject() async {
    try {
      final latest = await ProjectService.getProjectById(project.id);
      if (mounted && !_mediaBusy && !_isUpdatingStatus && !_isDeleting) {
        setState(() => _project = latest);
      }
    } catch (_) {
      /* Keep the supplied project. */
    }
  }

  Future<void> _manageCover({bool remove = false}) async {
    if (!_canManageMedia || _mediaBusy || _isDeleting || _isUpdatingStatus) {
      return;
    }
    setState(() => _mediaBusy = true);
    try {
      if (remove) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Remove cover image?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Remove'),
              ),
            ],
          ),
        );
        if (!mounted || confirmed != true) return;
        await MediaService.deleteProjectCover(project.id);
      } else {
        final media = await MediaPickerService.pickImage(
          source: ImageSource.gallery,
        );
        if (!mounted || media == null) return;
        await MediaService.uploadProjectCover(
          projectId: project.id,
          media: media,
        );
      }
      final updated = await ProjectService.getProjectById(project.id);
      if (mounted) setState(() => _project = updated);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _mediaBusy = false);
    }
  }

  Project get project => _project;

  @override
  void initState() {
    super.initState();
    _project = widget.project;
    _attachments = MediaService.getAttachments(project.id);
    unawaited(_refreshMediaProject());
    _checkProjectOwner();
    _checkBookmarkStatus();
    _checkLikeStatus();
    _checkCommentCount();
    _socketService = _createSocketService();
    unawaited(_socketService.setProjects([project.id]));
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _socketService.dispose();
    super.dispose();
  }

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
        unawaited(
          _recoverSocketSession(service, connectionToken, code, message),
        );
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
          _socketRetryUsed ||
          _isDeleting) {
        return;
      }

      final latestToken = await SecureStorageService.getToken();
      if (!mounted || !identical(_socketService, source) || _isDeleting) {
        return;
      }
      if (latestToken == null ||
          latestToken.trim().isEmpty ||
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
      unawaited(_socketService.setProjects([project.id]));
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

  void _onProjectChanged(String id, bool likes, bool comments) {
    if (!mounted || id != project.id || _isDeleting) return;
    _pendingLikes = _pendingLikes || likes;
    _pendingComments = _pendingComments || comments;
    _scheduleRefresh();
  }

  void _scheduleRefresh() {
    if (!mounted || _isDeleting || (!_pendingLikes && !_pendingComments)) {
      return;
    }
    if (_refreshTimer?.isActive ?? false) return;
    _refreshTimer = Timer(const Duration(milliseconds: 250), () {
      if (!mounted || _isDeleting) return;
      if (_pendingLikes && !_isCheckingLike && !_isUpdatingLike) {
        _pendingLikes = false;
        unawaited(_checkLikeStatus());
      }
      if (_pendingComments && !_isCheckingComments && !_isCommentsSheetOpen) {
        _pendingComments = false;
        unawaited(_checkCommentCount());
      }
    });
  }

  // Retrieve the current Like status and total Likes.
  Future<void> _checkLikeStatus() async {
    setState(() {
      _isCheckingLike = true;
      _likeStatusError = false;
    });

    try {
      final status = await LikeService.getLikeStatus(project.id);

      if (!mounted) return;

      setState(() {
        _likeStatus = status;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _likeStatusError = true;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isCheckingLike = false;
        });
        _scheduleRefresh();
      }
    }
  }

  // Like or unlike the current project.
  Future<void> _toggleLike() async {
    if (_isCheckingLike ||
        _isUpdatingLike ||
        _isDeleting ||
        _likeStatusError ||
        _likeStatus == null) {
      return;
    }

    setState(() {
      _isUpdatingLike = true;
    });

    try {
      final status = _likeStatus!.isLiked
          ? await LikeService.unlikeProject(project.id)
          : await LikeService.likeProject(project.id);

      if (!mounted) return;

      setState(() {
        _likeStatus = status;
      });
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );

      await _checkLikeStatus();
    } finally {
      if (mounted) {
        setState(() {
          _isUpdatingLike = false;
        });
        _scheduleRefresh();
      }
    }
  }

  // Build the Like button and total Like count.
  Widget _buildLikeButton() {
    if (_isCheckingLike) {
      return const Row(
        children: [
          SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: _primaryColor,
            ),
          ),
          SizedBox(width: 10),
          Text(
            'Loading...',
            style: TextStyle(color: _mutedColor, fontSize: 13),
          ),
        ],
      );
    }

    if (_likeStatusError || _likeStatus == null) {
      return TextButton.icon(
        onPressed: _isDeleting || _isUpdatingLike ? null : _checkLikeStatus,
        icon: const Icon(Icons.refresh),
        label: const Text('Retry likes'),
      );
    }

    final isLiked = _likeStatus!.isLiked;
    final totalLikes = _likeStatus!.totalLikes;
    final color = isLiked ? Colors.redAccent : _mutedColor;

    return OutlinedButton.icon(
      onPressed: _isUpdatingLike || _isDeleting ? null : _toggleLike,
      icon: _isUpdatingLike
          ? SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2, color: color),
            )
          : Icon(isLiked ? Icons.favorite : Icons.favorite_border, size: 22),
      label: Text(
        '$totalLikes ${totalLikes == 1 ? 'Like' : 'Likes'}',
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        backgroundColor: isLiked
            ? const Color(0xFFFFF0F2)
            : const Color(0xFFF7F8FC),
        side: const BorderSide(color: Color(0xFFE9ECF2)),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  // Retrieve the total number of comments without loading the full list.
  Future<void> _checkCommentCount() async {
    if (!mounted) return;
    setState(() {
      _isCheckingComments = true;
      _commentCountError = false;
    });

    try {
      final result = await CommentService.getComments(
        projectId: project.id,
        limit: 1,
      );
      if (!mounted) return;
      setState(() {
        _commentCount = result.totalComments;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _commentCountError = true;
      });
    } finally {
      if (mounted) {
        setState(() {
          _isCheckingComments = false;
        });
        _scheduleRefresh();
      }
    }
  }

  // Open the reusable comments sheet and synchronize the count.
  Future<void> _openComments() async {
    if (_isDeleting || _isCommentsSheetOpen || _isCheckingComments) {
      return;
    }

    setState(() => _isCommentsSheetOpen = true);
    try {
      await ProjectCommentsSheet.show(
        context,
        projectId: project.id,
        onCountChanged: (count) {
          if (!mounted) return;
          setState(() {
            _commentCount = count;
            _commentCountError = false;
          });
        },
      );
    } finally {
      if (mounted) {
        await _checkCommentCount();
        if (mounted) {
          setState(() => _isCommentsSheetOpen = false);
          _scheduleRefresh();
        }
      }
    }
  }

  Widget _buildCommentButton() {
    final count = _commentCount;
    final label = _isCheckingComments
        ? 'Loading...'
        : _commentCountError || count == null
        ? 'Comments'
        : '$count ${count == 1 ? 'Comment' : 'Comments'}';

    return OutlinedButton.icon(
      onPressed: _isDeleting || _isCommentsSheetOpen || _isCheckingComments
          ? null
          : _openComments,
      icon: _isCheckingComments
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: _primaryColor,
              ),
            )
          : const Icon(Icons.chat_bubble_outline, size: 20),
      label: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      style: OutlinedButton.styleFrom(
        foregroundColor: _mutedColor,
        backgroundColor: const Color(0xFFF7F8FC),
        side: const BorderSide(color: Color(0xFFE9ECF2)),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  // Check whether the current project is bookmarked.
  Future<void> _checkBookmarkStatus() async {
    setState(() {
      _isCheckingBookmark = true;
      _bookmarkStatusError = false;
    });

    try {
      final isBookmarked = await BookmarkService.isProjectBookmarked(
        project.id,
      );

      if (!mounted) return;

      setState(() {
        _isBookmarked = isBookmarked;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _bookmarkStatusError = true;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isCheckingBookmark = false;
        });
      }
    }
  }

  // Bookmark or remove the current project.
  Future<void> _toggleBookmark() async {
    if (_isUpdatingBookmark ||
        _isCheckingBookmark ||
        _isDeleting ||
        _bookmarkStatusError) {
      return;
    }

    setState(() {
      _isUpdatingBookmark = true;
    });

    try {
      final wasBookmarked = _isBookmarked;

      if (wasBookmarked) {
        await BookmarkService.removeBookmark(project.id);
      } else {
        await BookmarkService.bookmarkProject(project.id);
      }

      if (!mounted) return;

      setState(() {
        _isBookmarked = !wasBookmarked;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isBookmarked
                ? 'Project saved successfully!'
                : 'Project removed from saved projects.',
          ),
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

      await _checkBookmarkStatus();
    } finally {
      if (mounted) {
        setState(() {
          _isUpdatingBookmark = false;
        });
      }
    }
  }

  // Check whether the logged-in user owns this project.
  Future<void> _checkProjectOwner() async {
    try {
      final currentUser = await ApiService.getCurrentUser();

      if (!mounted) return;

      setState(() {
        final id = currentUser['id'];
        _currentUserId = id is String && id.isNotEmpty ? id : null;
        _isOwner = _currentUserId == project.ownerId;
        _isCheckingOwner = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _isOwner = false;
        _isCheckingOwner = false;
      });
    }
  }

  bool _moderationBusy = false;

  bool get _canModerate =>
      !_isCheckingOwner &&
      _currentUserId != null &&
      _currentUserId != project.ownerId &&
      !_isDeleting &&
      !_mediaBusy &&
      !_isUpdatingStatus &&
      !_moderationBusy;

  Future<void> _handleModerationAction(String action) async {
    if (!_canModerate) return;
    setState(() => _moderationBusy = true);
    try {
      final ownerId = project.ownerId;
      final ownerName = project.owner?.fullName ?? 'Project Owner';
      if (action == 'reportProject') {
        await ReportDialog.show(
          context,
          targetType: 'PROJECT',
          targetId: project.id,
          targetLabel: project.title,
        );
      } else if (action == 'reportOwner') {
        await ReportDialog.show(
          context,
          targetType: 'USER',
          targetId: ownerId,
          targetLabel: ownerName,
        );
      } else if (action == 'blockOwner') {
        final status = await ModerationService.getBlockStatus(userId: ownerId);
        if (!mounted) return;
        if (status['blockedByMe'] is! bool) {
          throw const FormatException('Invalid blocking status');
        }
        await BlockUserDialog.show(
          context,
          userId: ownerId,
          userName: ownerName,
          blockedByMe: status['blockedByMe'] == true,
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
    } finally {
      if (mounted) setState(() => _moderationBusy = false);
    }
  }

  Future<void> _messageOwner() async {
    final userId = _currentUserId;
    if (userId == null ||
        userId == project.ownerId ||
        _isOpeningChat ||
        _isDeleting) {
      return;
    }
    setState(() => _isOpeningChat = true);
    try {
      final conversation = await ChatService.createConversation(
        recipientId: project.ownerId,
      );
      if (!mounted) return;
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            conversation: conversation,
            currentUserId: userId,
            getToken: SecureStorageService.getToken,
            onSessionEnded: (code, message) {
              if (!mounted) return;
              unawaited(
                SessionRecoveryService.recover(
                  context: context,
                  code: code,
                  message: message,
                ),
              );
            },
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
    } finally {
      if (mounted) setState(() => _isOpeningChat = false);
    }
  }

  String _formatCategory(String category) {
    return category
        .toLowerCase()
        .split('_')
        .map((word) => word[0].toUpperCase() + word.substring(1))
        .join(' ');
  }

  String _formatDate(DateTime date) {
    final localDate = date.toLocal();

    return '${localDate.day.toString().padLeft(2, '0')}/'
        '${localDate.month.toString().padLeft(2, '0')}/'
        '${localDate.year}';
  }

  // Opens the join request dialog.
  Future<void> _showJoinRequestDialog() async {
    final message = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return const _JoinRequestDialog();
      },
    );

    if (!mounted || message == null) return;

    await _submitJoinRequest(message);
  }

  // Sends the join request to the backend.
  Future<void> _submitJoinRequest(String message) async {
    if (_isSubmitting) return;

    setState(() {
      _isSubmitting = true;
    });

    try {
      await JoinRequestService.submitJoinRequest(
        projectId: project.id,
        message: message,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Your join request has been submitted successfully!'),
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
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  // Confirm and apply an owner-only lifecycle transition.
  Future<void> _changeProjectStatus(String status) async {
    if (!_isOwner || _isUpdatingStatus || _isDeleting) return;
    final current = project.status;
    if (!((current == 'OPEN' && status == 'IN_PROGRESS') ||
        (current == 'IN_PROGRESS' && status == 'COMPLETED') ||
        ((current == 'OPEN' || current == 'IN_PROGRESS') &&
            status == 'CANCELLED'))) {
      return;
    }

    final action = status == 'IN_PROGRESS'
        ? 'Start Project'
        : status == 'COMPLETED'
        ? 'Complete Project'
        : 'Cancel Project';
    final message = status == 'IN_PROGRESS'
        ? 'Starting requires an accepted collaborator. Pending join requests will be rejected.'
        : status == 'COMPLETED'
        ? 'Collaborators will be able to rate each other. This project cannot be reopened.'
        : 'Pending join requests will be rejected. This project cannot be reopened.';
    setState(() => _isUpdatingStatus = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('$action?'),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Back'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Confirm'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
      final updated = await ProjectService.updateProjectStatus(
        projectId: project.id,
        status: status,
      );
      if (!mounted) return;
      setState(() => _project = updated);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Project status updated successfully.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
      // A timed-out request may still have succeeded on the server.
      try {
        final latest = await ProjectService.getProjectById(project.id);
        if (mounted) setState(() => _project = latest);
      } catch (_) {
        // Keep the last known project if refresh fails.
      }
    } finally {
      if (mounted) setState(() => _isUpdatingStatus = false);
    }
  }

  Widget _buildStatusControls() {
    final isOpen = project.status == 'OPEN';
    final busy = _isUpdatingStatus || _isDeleting || _mediaBusy;
    return _DetailsSection(
      title: 'Project Lifecycle',
      icon: Icons.flag_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_isUpdatingStatus) const LinearProgressIndicator(),
          ElevatedButton.icon(
            onPressed: busy
                ? null
                : () => _changeProjectStatus(
                    isOpen ? 'IN_PROGRESS' : 'COMPLETED',
                  ),
            icon: Icon(isOpen ? Icons.play_arrow : Icons.check_circle_outline),
            label: Text(isOpen ? 'Start Project' : 'Complete Project'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _primaryColor,
              foregroundColor: Colors.white,
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: busy ? null : () => _changeProjectStatus('CANCELLED'),
            icon: const Icon(Icons.cancel_outlined),
            label: const Text('Cancel Project'),
            style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
          ),
        ],
      ),
    );
  }

  // Opens the Edit Project screen.
  Future<void> _openEditProject() async {
    final updatedProject = await Navigator.push<Project>(
      context,
      MaterialPageRoute(
        builder: (context) => EditProjectScreen(project: project),
      ),
    );

    if (updatedProject != null && mounted) {
      setState(() {
        _project = updatedProject;
      });
    }
  }

  // Opens the Join Requests Management screen.
  void _openJoinRequests() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => JoinRequestsScreen(
          projectId: project.id,
          projectTitle: project.title,
        ),
      ),
    );
  }

  // Confirms and deletes the project.
  Future<void> _confirmDeleteProject() async {
    if (_isDeleting) return;

    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Delete Project?'),
          content: const Text(
            'Are you sure you want to delete this project? '
            'This action cannot be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (shouldDelete != true || !mounted) return;

    setState(() {
      _isDeleting = true;
    });

    try {
      await ProjectService.deleteProject(project.id);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Project deleted successfully!'),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
        ),
      );

      Navigator.pop(context, true);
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
        setState(() {
          _isDeleting = false;
        });
        _scheduleRefresh();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isOpen = project.status == 'OPEN';

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),
      appBar: AppBar(
        title: const Text(
          'Project Details',
          style: TextStyle(fontWeight: FontWeight.bold, color: _textColor),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        actions: [
          if (_isCheckingBookmark || _isUpdatingBookmark)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 18),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: _primaryColor,
                  ),
                ),
              ),
            )
          else if (_bookmarkStatusError)
            IconButton(
              onPressed: _isDeleting ? null : _checkBookmarkStatus,
              tooltip: 'Retry bookmark status',
              icon: const Icon(Icons.refresh, color: _primaryColor),
            )
          else
            IconButton(
              onPressed: _isDeleting ? null : _toggleBookmark,
              tooltip: _isBookmarked ? 'Remove bookmark' : 'Save project',
              icon: Icon(
                _isBookmarked ? Icons.bookmark : Icons.bookmark_border,
                color: _primaryColor,
                size: 27,
              ),
            ),
          if (!_isCheckingOwner && _currentUserId != null && !_isOwner)
            PopupMenuButton<String>(
              enabled: _canModerate,
              tooltip: 'Project safety options',
              onSelected: (action) =>
                  unawaited(_handleModerationAction(action)),
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'reportProject',
                  child: Text('Report project'),
                ),
                PopupMenuItem(
                  value: 'reportOwner',
                  child: Text('Report project owner'),
                ),
                PopupMenuItem(
                  value: 'blockOwner',
                  child: Text('Block or unblock owner'),
                ),
              ],
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (project.coverImageUrl?.isNotEmpty == true) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.network(
                  project.coverImageUrl!,
                  width: double.infinity,
                  height: 200,
                  fit: BoxFit.cover,
                  errorBuilder: (_, error, stackTrace) => const SizedBox(
                    height: 80,
                    child: Center(child: Text('Cover image unavailable')),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (_canManageMedia) ...[
              if (_mediaBusy) const LinearProgressIndicator(),
              OutlinedButton.icon(
                onPressed: _mediaBusy || _isDeleting || _isUpdatingStatus
                    ? null
                    : () => _manageCover(),
                icon: const Icon(Icons.image_outlined),
                label: const Text('Add or replace cover image'),
              ),
              if (project.coverImageUrl?.isNotEmpty == true)
                TextButton(
                  onPressed: _mediaBusy || _isDeleting || _isUpdatingStatus
                      ? null
                      : () => _manageCover(remove: true),
                  child: const Text('Remove cover image'),
                ),
              const SizedBox(height: 12),
            ],
            // Project information card.
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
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
                          style: const TextStyle(
                            color: _primaryColor,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      _StatusBadge(status: project.status),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    project.title,
                    style: const TextStyle(
                      fontSize: 24,
                      height: 1.3,
                      fontWeight: FontWeight.bold,
                      color: _textColor,
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'About this project',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: _textColor,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    project.description,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.7,
                      color: _mutedColor,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Divider(color: Color(0xFFE9ECF2)),
                  const SizedBox(height: 8),
                  // Project Like and Comment buttons.
                  Row(
                    children: [
                      Expanded(child: _buildLikeButton()),
                      const SizedBox(width: 8),
                      Expanded(child: _buildCommentButton()),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            if (project.hasCoordinates) ...[
              _DetailsSection(
                title: 'Project Location',
                icon: Icons.map_outlined,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (project.hasLocation) ...[
                      Text(project.location!),
                      const SizedBox(height: 12),
                    ],
                    ProjectMap(
                      key: ValueKey('${project.latitude},${project.longitude}'),
                      initialCenter: LatLng(
                        project.latitude!,
                        project.longitude!,
                      ),
                      selectedLocation: LatLng(
                        project.latitude!,
                        project.longitude!,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
            if (project.hasYoutubeVideo) ...[
              _DetailsSection(
                title: 'Project Video',
                icon: Icons.play_circle_outline,
                child: ProjectVideoPlayer(videoId: project.youtubeVideoId!),
              ),
              const SizedBox(height: 16),
            ],
            _buildAttachments(),
            const SizedBox(height: 16),
            // Required skills.
            _DetailsSection(
              title: 'Required Skills',
              icon: Icons.code_rounded,
              child: project.requiredSkills.isEmpty
                  ? const Text(
                      'No specific skills listed.',
                      style: TextStyle(color: _mutedColor, fontSize: 14),
                    )
                  : Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: project.requiredSkills.map((skill) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0F3FF),
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Text(
                            skill.skillName,
                            style: const TextStyle(
                              color: _primaryColor,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
            ),

            const SizedBox(height: 16),

            // Team information.
            _DetailsSection(
              title: 'Team Information',
              icon: Icons.groups_outlined,
              child: Column(
                children: [
                  _InfoRow(
                    icon: Icons.people_outline,
                    label: 'Maximum team size',
                    value: '${project.teamSize} members',
                  ),
                  const SizedBox(height: 14),
                  _InfoRow(
                    icon: Icons.person_outline,
                    label: 'Project owner',
                    value: project.owner?.fullName ?? 'Project Owner',
                  ),
                  const SizedBox(height: 14),
                  _InfoRow(
                    icon: Icons.people_alt_outlined,
                    label: 'Join requests',
                    value: '${project.joinRequestCount}',
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Additional information.
            _DetailsSection(
              title: 'Additional Information',
              icon: Icons.info_outline,
              child: Column(
                children: [
                  _InfoRow(
                    icon: Icons.location_on_outlined,
                    label: 'Location',
                    value: project.location?.isNotEmpty == true
                        ? project.location!
                        : 'Not specified',
                  ),
                  const SizedBox(height: 14),
                  _InfoRow(
                    icon: Icons.calendar_today_outlined,
                    label: 'Deadline',
                    value: project.deadline != null
                        ? _formatDate(project.deadline!)
                        : 'Not specified',
                  ),
                  const SizedBox(height: 14),
                  _InfoRow(
                    icon: Icons.access_time,
                    label: 'Created on',
                    value: _formatDate(project.createdAt),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            if (project.status == 'COMPLETED') ...[
              _CompletedRatingAction(
                key: ValueKey(project.id),
                project: project,
              ),
              const SizedBox(height: 12),
            ],
            // Owner-only project management buttons.
            if (_isOwner && (isOpen || project.status == 'IN_PROGRESS')) ...[
              _buildStatusControls(),
              const SizedBox(height: 12),
              // Edit Project button.
              SizedBox(
                width: double.infinity,
                height: 52,
                child: OutlinedButton.icon(
                  onPressed: _isUpdatingStatus || _isDeleting || _mediaBusy
                      ? null
                      : _openEditProject,
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text(
                    'Edit Project',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _primaryColor,
                    side: const BorderSide(color: _primaryColor),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // Manage Join Requests button.
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: _isUpdatingStatus || _isDeleting || _mediaBusy
                      ? null
                      : _openJoinRequests,
                  icon: const Icon(Icons.manage_accounts_outlined),
                  label: const Text(
                    'Manage Join Requests',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primaryColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // Delete Project button.
              SizedBox(
                width: double.infinity,
                height: 52,
                child: OutlinedButton.icon(
                  onPressed: _isDeleting || _isUpdatingStatus || _mediaBusy
                      ? null
                      : _confirmDeleteProject,
                  icon: _isDeleting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.red,
                          ),
                        )
                      : const Icon(Icons.delete_outline),
                  label: Text(
                    _isDeleting ? 'Deleting Project...' : 'Delete Project',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red,
                    side: const BorderSide(color: Colors.red),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                ),
              ),
            ],

            if (!_isCheckingOwner && !_isOwner && _currentUserId != null) ...[
              SizedBox(
                width: double.infinity,
                height: 52,
                child: OutlinedButton.icon(
                  onPressed: _isOpeningChat || _isDeleting
                      ? null
                      : _messageOwner,
                  icon: _isOpeningChat
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.chat_bubble_outline),
                  label: Text(
                    _isOpeningChat
                        ? 'Opening chat...'
                        : 'Message Project Owner',
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],

            // Applicant-only Request to Join button.
            if (!_isCheckingOwner && !_isOwner && isOpen) ...[
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: !_isSubmitting ? _showJoinRequestDialog : null,
                  icon: _isSubmitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.group_add_outlined),
                  label: Text(
                    _isSubmitting ? 'Submitting Request...' : 'Request to Join',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primaryColor,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: Colors.grey.shade300,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                ),
              ),
            ],

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}

// Join request dialog.
class _JoinRequestDialog extends StatefulWidget {
  const _JoinRequestDialog();

  @override
  State<_JoinRequestDialog> createState() => _JoinRequestDialogState();
}

class _JoinRequestDialogState extends State<_JoinRequestDialog> {
  static const Color _primaryColor = Color(0xFF3157D5);
  static const Color _mutedColor = Color(0xFF687386);

  final TextEditingController _messageController = TextEditingController();

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(
        'Request to Join',
        style: TextStyle(fontWeight: FontWeight.bold),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Introduce yourself and explain why you want '
            'to join this project. This message is optional.',
            style: TextStyle(fontSize: 13, height: 1.5, color: _mutedColor),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _messageController,
            maxLength: 1000,
            maxLines: 4,
            decoration: InputDecoration(
              hintText: 'Write your message...',
              alignLabelWithHint: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.pop(context);
          },
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () {
            Navigator.pop(context, _messageController.text);
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: _primaryColor,
            foregroundColor: Colors.white,
          ),
          child: const Text('Submit Request'),
        ),
      ],
    );
  }
}

// Reusable details section.
class _DetailsSection extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;

  const _DetailsSection({
    required this.title,
    required this.icon,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE9ECF2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: const Color(0xFF3157D5), size: 21),
              const SizedBox(width: 9),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF172033),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          child,
        ],
      ),
    );
  }
}

// Reusable information row.
class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 19, color: const Color(0xFF687386)),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, color: Color(0xFF687386)),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Color(0xFF172033),
            ),
          ),
        ),
      ],
    );
  }
}

// Project status badge.
class _StatusBadge extends StatelessWidget {
  final String status;

  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final bool isOpen = status == 'OPEN';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: isOpen ? const Color(0xFFEAF7EF) : const Color(0xFFF1F1F1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status,
        style: TextStyle(
          color: isOpen ? const Color(0xFF21864B) : Colors.grey.shade700,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

class _CompletedRatingAction extends StatefulWidget {
  final Project project;
  const _CompletedRatingAction({super.key, required this.project});
  @override
  State<_CompletedRatingAction> createState() => _CompletedRatingActionState();
}

class _CompletedRatingActionState extends State<_CompletedRatingAction> {
  late Future<RatingCandidatesResult> _future;
  @override
  void initState() {
    super.initState();
    _future = RatingService.getRatingCandidates(projectId: widget.project.id);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<RatingCandidatesResult>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LinearProgressIndicator();
        }
        if (snapshot.hasError) {
          final error = snapshot.error.toString();
          if (error.contains('You are not a collaborator')) {
            return const SizedBox.shrink();
          }
          return OutlinedButton.icon(
            onPressed: () => setState(() {
              _future = RatingService.getRatingCandidates(
                projectId: widget.project.id,
              );
            }),
            icon: const Icon(Icons.refresh),
            label: const Text('Retry rating eligibility check'),
          );
        }
        if (snapshot.data?.candidates.isNotEmpty != true) {
          return const SizedBox.shrink();
        }
        return FilledButton.icon(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => CollaboratorRatingScreen(
                projectId: widget.project.id,
                projectTitle: widget.project.title,
              ),
            ),
          ),
          icon: const Icon(Icons.star_outline),
          label: const Text('Rate Collaborators'),
        );
      },
    );
  }
}
