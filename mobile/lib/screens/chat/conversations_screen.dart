import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/conversation.dart';
import '../../services/chat_service.dart';
import '../../services/socket_service.dart';
import 'user_search_screen.dart';

class ConversationsScreen extends StatefulWidget {
  const ConversationsScreen({
    super.key,
    required this.currentUserId,
    required this.getToken,
    required this.onOpenConversation,
    this.onSessionEnded,
  });

  final String currentUserId;

  final Future<String?> Function() getToken;

  final Future<void> Function(BuildContext context, Conversation conversation)
  onOpenConversation;

  final void Function(String code, String message)? onSessionEnded;

  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
  static const Color _primary = Color(0xFF3157D5);
  static const Color _background = Color(0xFFF7F8FC);
  static const Color _text = Color(0xFF172033);
  static const Color _muted = Color(0xFF687386);

  late final SocketService _socketService;

  List<Conversation> _conversations = [];

  bool _isLoading = true;
  bool _isFetching = false;
  bool _refreshPending = false;
  bool _hasNextPage = false;
  bool _isNavigating = false;

  int _page = 1;

  String? _error;

  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();

    _socketService = SocketService(
      getToken: widget.getToken,
      onChanged: (_, _, _) {},
      onConnected: _scheduleRefresh,
      onConversationChanged: (_) => _scheduleRefresh(),
      onNewMessage: (_, _) => _scheduleRefresh(),
      onMessagesRead: (_, _, _, _) => _scheduleRefresh(),
      onSessionEnded: (code, message) {
        if (!mounted) return;

        widget.onSessionEnded?.call(code, message);
      },
    );

    unawaited(_socketService.connect());
    unawaited(_loadConversations());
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
        unawaited(_loadConversations(silent: true));
      }
    });
  }

  Future<void> _loadConversations({
    bool loadMore = false,
    bool silent = false,
  }) async {
    if (!mounted) return;

    if (_isFetching) {
      if (!loadMore) {
        _refreshPending = true;
      }
      return;
    }

    if (loadMore && !_hasNextPage) return;

    _isFetching = true;

    final requestedPage = loadMore ? _page + 1 : 1;

    if (!silent) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }

    try {
      final result = await ChatService.getConversations(
        page: requestedPage,
        limit: 20,
      );

      if (!mounted) return;

      setState(() {
        if (loadMore) {
          final existingIds = _conversations
              .map((conversation) => conversation.id)
              .toSet();

          _conversations.addAll(
            result.conversations.where(
              (conversation) => existingIds.add(conversation.id),
            ),
          );
        } else {
          _conversations = result.conversations;
        }

        _page = result.pagination.currentPage;
        _hasNextPage = result.pagination.hasNextPage;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      _isFetching = false;

      if (mounted) {
        setState(() {
          _isLoading = false;
        });

        if (_refreshPending) {
          _refreshPending = false;
          _scheduleRefresh();
        }
      }
    }
  }

  Future<void> _openConversation(Conversation conversation) async {
    if (_isNavigating) return;

    _isNavigating = true;

    try {
      await widget.onOpenConversation(context, conversation);
    } finally {
      _isNavigating = false;

      if (mounted) {
        await _loadConversations(silent: true);
      }
    }
  }

  Future<void> _startNewConversation() async {
    if (_isNavigating) return;

    _isNavigating = true;

    Conversation? conversation;

    try {
      conversation = await Navigator.push<Conversation>(
        context,
        MaterialPageRoute(builder: (_) => const UserSearchScreen()),
      );
    } finally {
      _isNavigating = false;
    }

    if (!mounted) return;

    if (conversation != null) {
      await _openConversation(conversation);
    } else {
      await _loadConversations(silent: true);
    }
  }

  String _initial(String name) {
    final value = name.trim();

    return value.isEmpty ? '?' : value.characters.first.toUpperCase();
  }

  String _formatTime(DateTime? value) {
    if (value == null) return '';

    final date = value.toLocal();
    final now = DateTime.now();

    final isToday =
        date.year == now.year && date.month == now.month && date.day == now.day;

    if (isToday) {
      final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;

      final minute = date.minute.toString().padLeft(2, '0');

      final period = date.hour >= 12 ? 'PM' : 'AM';

      return '$hour:$minute $period';
    }

    if (date.year == now.year) {
      return '${date.day}/${date.month}';
    }

    return '${date.day}/${date.month}/${date.year}';
  }

  Widget _buildBlockingIndicator(Conversation conversation) {
    if (conversation.canSendMessages) {
      return const SizedBox.shrink();
    }

    final color = conversation.blockedByMe ? Colors.red.shade700 : _muted;

    return Padding(
      padding: const EdgeInsets.only(top: 7),
      child: Row(
        children: [
          Icon(Icons.block, size: 14, color: color),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              conversation.blockedByMe
                  ? 'You blocked this user'
                  : 'Messaging unavailable',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConversation(Conversation conversation) {
    final user = conversation.otherUser(widget.currentUserId);

    final message = conversation.lastMessage;
    final unread = conversation.unreadCount;

    final preview = message == null
        ? conversation.canSendMessages
              ? 'Start a conversation'
              : 'No previous messages'
        : message.senderId == widget.currentUserId
        ? 'You: ${message.content}'
        : message.content;

    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: unread > 0 ? const Color(0xFFCCD7FF) : const Color(0xFFE9ECF2),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openConversation(conversation),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              CircleAvatar(
                radius: 27,
                backgroundColor: const Color(0xFFE8EDFF),
                child: Text(
                  _initial(user.fullName),
                  style: const TextStyle(
                    color: _primary,
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.fullName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _text,
                        fontSize: 16,
                        fontWeight: unread > 0
                            ? FontWeight.bold
                            : FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: unread > 0 ? _text : _muted,
                        fontWeight: unread > 0
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                    ),
                    _buildBlockingIndicator(conversation),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _formatTime(conversation.lastMessageAt),
                    style: const TextStyle(color: _muted, fontSize: 11),
                  ),
                  if (unread > 0) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _primary,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        unread > 99 ? '99+' : unread.toString(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 80),
      child: Column(
        children: [
          const Icon(Icons.forum_outlined, size: 65, color: _muted),
          const SizedBox(height: 18),
          Text(
            _error == null
                ? 'No conversations yet'
                : 'Unable to load conversations',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _text,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _error ?? 'Find someone and start collaborating.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: _muted),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _error == null
                ? _startNewConversation
                : () => _loadConversations(),
            icon: Icon(
              _error == null ? Icons.add_comment_outlined : Icons.refresh,
            ),
            label: Text(_error == null ? 'Start a conversation' : 'Retry'),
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
        title: const Text('Messages'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () {
              unawaited(_socketService.connect());
              unawaited(_loadConversations());
            },
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'New conversation',
            onPressed: _startNewConversation,
            icon: const Icon(Icons.edit_square, color: _primary),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: _primary,
        foregroundColor: Colors.white,
        onPressed: _startNewConversation,
        child: const Icon(Icons.add_comment_outlined),
      ),
      body: _isLoading && _conversations.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () async {
                unawaited(_socketService.connect());
                await _loadConversations();
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                children: [
                  if (_conversations.isEmpty)
                    _buildEmptyState()
                  else ...[
                    ..._conversations.map(_buildConversation),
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
                        onPressed: () => _loadConversations(loadMore: true),
                        child: const Text('Load more'),
                      ),
                  ],
                ],
              ),
            ),
    );
  }
}
