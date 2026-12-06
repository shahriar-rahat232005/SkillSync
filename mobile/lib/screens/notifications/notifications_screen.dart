import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/notification.dart';
import '../../services/notification_service.dart';
import '../../services/socket_service.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    required this.getToken,
    required this.onOpenNotification,
    this.onSessionEnded,
  });

  final Future<String?> Function() getToken;

  final Future<void> Function(
    BuildContext context,
    AppNotification notification,
  )
  onOpenNotification;

  final void Function(String code, String message)? onSessionEnded;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  static const Color _primary = Color(0xFF3157D5);
  static const Color _background = Color(0xFFF7F8FC);
  static const Color _text = Color(0xFF172033);
  static const Color _muted = Color(0xFF687386);

  late final SocketService _socketService;

  List<AppNotification> _notifications = [];

  final Set<String> _processingIds = {};

  bool _isLoading = true;
  bool _isFetching = false;
  bool _refreshPending = false;
  bool _unreadOnly = false;
  bool _hasNextPage = false;
  bool _isMarkingAll = false;
  bool _isNavigating = false;

  int _page = 1;
  int _unreadCount = 0;
  int _filterVersion = 0;

  String? _error;

  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();

    _socketService = SocketService(
      getToken: widget.getToken,
      onChanged: (_, _, _) {},
      onConnected: _scheduleRefresh,
      onNewNotification: (_) => _scheduleRefresh(),
      onNotificationChanged: _scheduleRefresh,
      onSessionEnded: (code, message) {
        if (!mounted) return;

        widget.onSessionEnded?.call(code, message);
      },
    );

    unawaited(_socketService.connect());
    unawaited(_loadNotifications());
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _socketService.dispose();
    super.dispose();
  }

  void _scheduleRefresh() {
    if (!mounted) return;

    _refreshTimer?.cancel();

    _refreshTimer = Timer(const Duration(milliseconds: 250), () {
      if (mounted) {
        unawaited(_loadNotifications(silent: true));
      }
    });
  }

  Future<void> _loadNotifications({
    bool loadMore = false,
    bool silent = false,
  }) async {
    if (!mounted) return;

    if (_isFetching) {
      if (!loadMore) _refreshPending = true;
      return;
    }

    if (loadMore && !_hasNextPage) return;

    _isFetching = true;

    final requestedPage = loadMore ? _page + 1 : 1;
    final version = _filterVersion;
    final unreadOnly = _unreadOnly;

    if (!silent) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }

    try {
      final result = await NotificationService.getNotifications(
        page: requestedPage,
        limit: 20,
        unreadOnly: unreadOnly,
      );

      if (!mounted || version != _filterVersion) {
        return;
      }

      setState(() {
        if (loadMore) {
          final existingIds = _notifications
              .map((notification) => notification.id)
              .toSet();

          _notifications.addAll(
            result.notifications.where(
              (notification) => existingIds.add(notification.id),
            ),
          );
        } else {
          _notifications = result.notifications;
        }

        _unreadCount = result.unreadCount;
        _page = result.pagination.currentPage;
        _hasNextPage = result.pagination.hasNextPage;
        _error = null;
      });
    } catch (error) {
      if (!mounted || version != _filterVersion) {
        return;
      }

      setState(() {
        _error = _errorText(error);
      });
    } finally {
      _isFetching = false;

      if (mounted) {
        if (version == _filterVersion) {
          setState(() {
            _isLoading = false;
          });
        }

        if (_refreshPending) {
          _refreshPending = false;
          unawaited(_loadNotifications());
        }
      }
    }
  }

  void _changeFilter(bool unreadOnly) {
    if (_unreadOnly == unreadOnly) return;

    setState(() {
      _unreadOnly = unreadOnly;
      _filterVersion++;
      _notifications = [];
      _page = 1;
      _hasNextPage = false;
      _error = null;
      _isLoading = true;
    });

    unawaited(_loadNotifications());
  }

  Future<AppNotification?> _markAsRead(AppNotification notification) async {
    if (notification.isRead) return notification;

    if (_processingIds.contains(notification.id)) {
      return null;
    }

    setState(() {
      _processingIds.add(notification.id);
    });

    try {
      final updated = await NotificationService.markAsRead(
        notificationId: notification.id,
      );

      if (!mounted) return null;

      setState(() {
        final index = _notifications.indexWhere(
          (item) => item.id == updated.id,
        );

        if (index != -1) {
          if (_notifications[index].isUnread && _unreadCount > 0) {
            _unreadCount--;
          }

          if (_unreadOnly) {
            _notifications.removeAt(index);
          } else {
            _notifications[index] = updated;
          }
        }
      });

      _scheduleRefresh();

      return updated;
    } catch (error) {
      _showError(error);
      return null;
    } finally {
      if (mounted) {
        setState(() {
          _processingIds.remove(notification.id);
        });
      }
    }
  }

  Future<void> _markAllAsRead() async {
    if (_isMarkingAll || _unreadCount == 0) return;

    setState(() {
      _isMarkingAll = true;
    });

    try {
      await NotificationService.markAllAsRead();

      if (!mounted) return;

      await _loadNotifications(silent: true);
    } catch (error) {
      _showError(error);
    } finally {
      if (mounted) {
        setState(() {
          _isMarkingAll = false;
        });
      }
    }
  }

  Future<void> _deleteNotification(AppNotification notification) async {
    if (_processingIds.contains(notification.id)) return;

    setState(() {
      _processingIds.add(notification.id);
    });

    try {
      await NotificationService.deleteNotification(
        notificationId: notification.id,
      );

      if (!mounted) return;

      setState(() {
        final index = _notifications.indexWhere(
          (item) => item.id == notification.id,
        );

        if (index != -1) {
          if (_notifications[index].isUnread && _unreadCount > 0) {
            _unreadCount--;
          }

          _notifications.removeAt(index);
        }
      });

      _scheduleRefresh();
    } catch (error) {
      _showError(error);
    } finally {
      if (mounted) {
        setState(() {
          _processingIds.remove(notification.id);
        });
      }
    }
  }

  Future<void> _openNotification(AppNotification notification) async {
    if (_isNavigating || _processingIds.contains(notification.id)) {
      return;
    }

    _isNavigating = true;

    try {
      final updated = notification.isRead
          ? notification
          : await _markAsRead(notification);

      if (!mounted || updated == null) return;

      await widget.onOpenNotification(context, updated);
    } catch (error) {
      _showError(error);
    } finally {
      _isNavigating = false;

      if (mounted) {
        _scheduleRefresh();
      }
    }
  }

  String _errorText(Object error) {
    return error.toString().replaceFirst('Exception: ', '');
  }

  void _showError(Object error) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(_errorText(error)), backgroundColor: Colors.red),
    );
  }

  (IconData, Color) _notificationStyle(AppNotificationType type) {
    switch (type) {
      case AppNotificationType.newMessage:
        return (Icons.chat_bubble_outline, _primary);

      case AppNotificationType.joinRequest:
        return (Icons.person_add_alt_1, Colors.orange);

      case AppNotificationType.joinRequestAccepted:
        return (Icons.check_circle_outline, Colors.green);

      case AppNotificationType.joinRequestRejected:
        return (Icons.cancel_outlined, Colors.red);

      case AppNotificationType.projectLike:
        return (Icons.favorite_border, Colors.red);

      case AppNotificationType.projectComment:
        return (Icons.comment_outlined, _primary);

      case AppNotificationType.projectStatusChanged:
        return (Icons.update, Colors.teal);

      case AppNotificationType.newRating:
        return (Icons.star_outline, Colors.amber.shade800);

      case AppNotificationType.unknown:
        return (Icons.notifications_outlined, _muted);
    }
  }

  String _formatTime(DateTime value) {
    final date = value.toLocal();
    final difference = DateTime.now().difference(date);

    if (difference.inMinutes < 1) return 'Just now';

    if (difference.inHours < 1) {
      return '${difference.inMinutes}m ago';
    }

    if (difference.inDays < 1) {
      return '${difference.inHours}h ago';
    }

    if (difference.inDays < 7) {
      return '${difference.inDays}d ago';
    }

    return '${date.day}/${date.month}/${date.year}';
  }

  Widget _buildNotification(AppNotification notification) {
    final (icon, color) = _notificationStyle(notification.type);

    final processing = _processingIds.contains(notification.id);

    return Card(
      color: notification.isUnread ? const Color(0xFFF0F4FF) : Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: notification.isUnread
              ? const Color(0xFFCCD7FF)
              : const Color(0xFFE9ECF2),
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
        leading: CircleAvatar(
          radius: 24,
          backgroundColor: color.withValues(alpha: 0.12),
          child: Icon(icon, color: color),
        ),
        title: Text(
          notification.title,
          style: TextStyle(
            color: _text,
            fontWeight: notification.isUnread
                ? FontWeight.bold
                : FontWeight.w600,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(notification.content, style: const TextStyle(color: _muted)),
              const SizedBox(height: 8),
              Text(
                _formatTime(notification.createdAt),
                style: const TextStyle(color: _muted, fontSize: 11),
              ),
            ],
          ),
        ),
        onTap: processing ? null : () => _openNotification(notification),
        trailing: processing
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (notification.isUnread)
                    const Icon(Icons.circle, color: _primary, size: 9),
                  PopupMenuButton<String>(
                    onSelected: (value) {
                      if (value == 'read') {
                        unawaited(_markAsRead(notification));
                      } else if (value == 'delete') {
                        unawaited(_deleteNotification(notification));
                      }
                    },
                    itemBuilder: (_) => [
                      if (notification.isUnread)
                        const PopupMenuItem(
                          value: 'read',
                          child: Text('Mark as read'),
                        ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete'),
                      ),
                    ],
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 80),
      child: Column(
        children: [
          const Icon(Icons.notifications_none, size: 65, color: _muted),
          const SizedBox(height: 16),
          Text(
            _error != null
                ? 'Unable to load notifications'
                : _unreadOnly
                ? 'You are all caught up!'
                : 'No notifications yet',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _text,
              fontSize: 19,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _error ??
                (_unreadOnly
                    ? 'You have no unread notifications.'
                    : 'Your project and message updates '
                          'will appear here.'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: _muted),
          ),
          if (_error != null)
            TextButton(
              onPressed: () => _loadNotifications(),
              child: const Text('Retry'),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _text,
        title: const Text('Notifications'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () {
              unawaited(_socketService.connect());
              unawaited(_loadNotifications());
            },
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Mark all as read',
            onPressed: _isMarkingAll || _unreadCount == 0
                ? null
                : _markAllAsRead,
            icon: _isMarkingAll
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.done_all),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('All'),
                  selected: !_unreadOnly,
                  onSelected: (_) => _changeFilter(false),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text('Unread ($_unreadCount)'),
                  selected: _unreadOnly,
                  onSelected: (_) => _changeFilter(true),
                ),
              ],
            ),
          ),
          Expanded(
            child: _isLoading && _notifications.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: () async {
                      unawaited(_socketService.connect());
                      await _loadNotifications();
                    },
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      children: [
                        if (_notifications.isEmpty)
                          _buildEmptyState()
                        else ...[
                          ..._notifications.map(_buildNotification),
                          if (_error != null)
                            Padding(
                              padding: const EdgeInsets.all(12),
                              child: Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.red),
                              ),
                            ),
                          if (_isLoading)
                            const Center(
                              child: Padding(
                                padding: EdgeInsets.all(16),
                                child: CircularProgressIndicator(),
                              ),
                            )
                          else if (_hasNextPage)
                            OutlinedButton(
                              onPressed: () =>
                                  _loadNotifications(loadMore: true),
                              child: const Text('Load more'),
                            ),
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
