import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/conversation.dart';
import '../../models/message.dart';
import '../../services/chat_service.dart';
import '../../services/socket_service.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.conversation,
    required this.currentUserId,
    required this.getToken,
    this.onSessionEnded,
  });

  final Conversation conversation;
  final String currentUserId;
  final Future<String?> Function() getToken;

  final void Function(String code, String message)? onSessionEnded;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  static const Color _primary = Color(0xFF3157D5);
  static const Color _background = Color(0xFFF7F8FC);
  static const Color _text = Color(0xFF172033);
  static const Color _muted = Color(0xFF687386);

  final TextEditingController _messageController = TextEditingController();

  final ScrollController _scrollController = ScrollController();

  late final SocketService _socketService;

  final List<ChatMessage> _messages = [];

  bool _isLoading = true;
  bool _isFetching = false;
  bool _isSending = false;
  bool _isMarkingRead = false;
  bool _refreshPending = false;
  bool _hasNextPage = false;
  bool _isForeground = true;

  int _page = 1;

  String? _error;

  Timer? _readTimer;

  String get _conversationId => widget.conversation.id;

  ChatUser get _otherUser =>
      widget.conversation.otherUser(widget.currentUserId);

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    _socketService = SocketService(
      getToken: widget.getToken,
      onChanged: (_, _, _) {},
      onConnected: () {
        unawaited(_loadMessages());
      },
      onNewMessage: _onNewMessage,
      onMessagesRead: _onMessagesRead,
      onSessionEnded: (code, message) {
        if (!mounted) return;
        widget.onSessionEnded?.call(code, message);
      },
    );

    unawaited(_socketService.connect());
    unawaited(_loadMessages());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isForeground = state == AppLifecycleState.resumed;

    if (_isForeground && mounted) {
      unawaited(_socketService.connect());
      unawaited(_loadMessages());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _readTimer?.cancel();
    _socketService.dispose();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  int _compareMessages(ChatMessage a, ChatMessage b) {
    final result = b.createdAt.compareTo(a.createdAt);

    return result != 0 ? result : b.id.compareTo(a.id);
  }

  void _mergeMessages(Iterable<ChatMessage> incoming) {
    final byId = {for (final message in _messages) message.id: message};

    for (final message in incoming) {
      final existing = byId[message.id];

      if (existing?.readAt != null && message.readAt == null) {
        byId[message.id] = message.copyWith(readAt: existing!.readAt);
      } else {
        byId[message.id] = message;
      }
    }

    _messages
      ..clear()
      ..addAll(byId.values)
      ..sort(_compareMessages);
  }

  Future<void> _loadMessages({bool loadMore = false}) async {
    if (!mounted) return;

    if (_isFetching) {
      if (!loadMore) _refreshPending = true;
      return;
    }

    if (loadMore && !_hasNextPage) return;

    _isFetching = true;

    final requestedPage = loadMore ? _page + 1 : 1;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final result = await ChatService.getMessages(
        conversationId: _conversationId,
        page: requestedPage,
        limit: 20,
      );

      if (!mounted) return;

      setState(() {
        _mergeMessages(result.messages);
        _page = result.pagination.currentPage;
        _hasNextPage = result.pagination.hasNextPage;
      });

      _scheduleMarkRead();
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _error = _errorText(error);
      });
    } finally {
      _isFetching = false;

      if (mounted) {
        setState(() {
          _isLoading = false;
        });

        if (_refreshPending) {
          _refreshPending = false;
          unawaited(_loadMessages());
        }
      }
    }
  }

  void _onNewMessage(String conversationId, ChatMessage message) {
    if (!mounted || conversationId != _conversationId) {
      return;
    }

    final nearBottom =
        !_scrollController.hasClients || _scrollController.offset < 150;

    setState(() {
      _mergeMessages([message]);
    });

    if (nearBottom || message.senderId == widget.currentUserId) {
      _scrollToBottom();
    }

    _scheduleMarkRead();
  }

  void _onMessagesRead(
    String conversationId,
    String readerId,
    String messageId,
    DateTime readAt,
  ) {
    if (!mounted || conversationId != _conversationId) {
      return;
    }

    final index = _messages.indexWhere((message) => message.id == messageId);

    if (index == -1) {
      unawaited(_loadMessages());
      return;
    }

    final target = _messages[index];

    setState(() {
      for (var i = 0; i < _messages.length; i++) {
        final message = _messages[i];

        if (message.senderId != readerId &&
            !message.isRead &&
            _compareMessages(message, target) >= 0) {
          _messages[i] = message.copyWith(readAt: readAt);
        }
      }
    });
  }

  void _scheduleMarkRead() {
    if (!mounted || !_isForeground) return;

    _readTimer?.cancel();

    _readTimer = Timer(const Duration(milliseconds: 350), () {
      unawaited(_markMessagesRead());
    });
  }

  Future<void> _markMessagesRead() async {
    if (!mounted ||
        !_isForeground ||
        _isMarkingRead ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }

    ChatMessage? target;

    for (final message in _messages) {
      if (message.senderId != widget.currentUserId && !message.isRead) {
        target = message;
        break;
      }
    }

    if (target == null) return;

    final targetId = target.id;
    var succeeded = false;

    _isMarkingRead = true;

    try {
      final result = await ChatService.markMessagesRead(
        conversationId: _conversationId,
        messageId: targetId,
      );

      if (!mounted) return;

      _onMessagesRead(
        _conversationId,
        widget.currentUserId,
        targetId,
        result.readAt,
      );

      succeeded = true;
    } catch (error) {
      debugPrint('Unable to mark messages as read: $error');
    } finally {
      _isMarkingRead = false;

      if (mounted && succeeded) {
        _scheduleMarkRead();
      }
    }
  }

  Future<void> _sendMessage() async {
    final content = _messageController.text.trim();

    if (_isSending || content.isEmpty) return;

    setState(() {
      _isSending = true;
    });

    try {
      final message = await ChatService.sendMessage(
        conversationId: _conversationId,
        content: content,
      );

      if (!mounted) return;

      setState(() {
        _mergeMessages([message]);

        if (_messageController.text.trim() == content) {
          _messageController.clear();
        }
      });

      _scrollToBottom();
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_errorText(error)), backgroundColor: Colors.red),
      );

      unawaited(_loadMessages());
    } finally {
      if (mounted) {
        setState(() {
          _isSending = false;
        });
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) {
        return;
      }

      unawaited(
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        ),
      );
    });
  }

  String _errorText(Object error) {
    return error.toString().replaceFirst('Exception: ', '');
  }

  String _initial(String name) {
    final value = name.trim();

    return value.isEmpty ? '?' : value.characters.first.toUpperCase();
  }

  String _formatTime(DateTime value) {
    final date = value.toLocal();
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    final period = date.hour >= 12 ? 'PM' : 'AM';

    return '$hour:$minute $period';
  }

  String _formatDate(DateTime value) {
    final date = value.toLocal();
    final now = DateTime.now();

    if (_sameDay(date, now)) return 'Today';

    final yesterday = DateTime(now.year, now.month, now.day - 1);

    if (_sameDay(date, yesterday)) return 'Yesterday';

    return '${date.day}/${date.month}/${date.year}';
  }

  bool _sameDay(DateTime a, DateTime b) {
    final first = a.toLocal();
    final second = b.toLocal();

    return first.year == second.year &&
        first.month == second.month &&
        first.day == second.day;
  }

  Widget _buildMessage(ChatMessage message) {
    final isMine = message.senderId == widget.currentUserId;

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.76,
        ),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.fromLTRB(13, 10, 13, 8),
        decoration: BoxDecoration(
          color: isMine ? _primary : Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(isMine ? 18 : 4),
            bottomRight: Radius.circular(isMine ? 4 : 18),
          ),
          border: isMine ? null : Border.all(color: const Color(0xFFE9ECF2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              widthFactor: 1,
              child: SelectableText(
                message.content,
                style: TextStyle(
                  color: isMine ? Colors.white : _text,
                  fontSize: 15,
                ),
              ),
            ),
            const SizedBox(height: 5),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _formatTime(message.createdAt),
                  style: TextStyle(
                    color: isMine ? Colors.white70 : _muted,
                    fontSize: 10,
                  ),
                ),
                if (isMine) ...[
                  const SizedBox(width: 5),
                  Icon(
                    message.isRead ? Icons.done_all : Icons.check,
                    size: 15,
                    color: message.isRead
                        ? const Color(0xFF9DE8FF)
                        : Colors.white70,
                    semanticLabel: message.isRead ? 'Read' : 'Sent',
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHistory() {
    if (_messages.isEmpty) {
      if (_isLoading) {
        return const Center(child: CircularProgressIndicator());
      }

      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.chat_bubble_outline, size: 58, color: _muted),
              const SizedBox(height: 16),
              Text(
                _error ?? 'Start the conversation!',
                textAlign: TextAlign.center,
                style: const TextStyle(color: _muted),
              ),
              if (_error != null)
                TextButton(
                  onPressed: () => _loadMessages(),
                  child: const Text('Retry'),
                ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      controller: _scrollController,
      reverse: true,
      padding: const EdgeInsets.all(16),
      itemCount: _messages.length + 1,
      itemBuilder: (context, index) {
        if (index == _messages.length) {
          if (_isLoading) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: CircularProgressIndicator(),
              ),
            );
          }

          if (_error != null) {
            return TextButton(
              onPressed: () => _loadMessages(),
              child: Text('Retry: $_error'),
            );
          }

          return _hasNextPage
              ? TextButton(
                  onPressed: () => _loadMessages(loadMore: true),
                  child: const Text('Load older messages'),
                )
              : const SizedBox.shrink();
        }

        final message = _messages[index];

        final showDate =
            index == _messages.length - 1 ||
            !_sameDay(message.createdAt, _messages[index + 1].createdAt);

        return Column(
          children: [
            if (showDate)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Text(
                  _formatDate(message.createdAt),
                  style: const TextStyle(color: _muted, fontSize: 12),
                ),
              ),
            _buildMessage(message),
          ],
        );
      },
    );
  }

  Widget _buildComposer() {
    return SafeArea(
      top: false,
      child: Container(
        color: Colors.white,
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _messageController,
                minLines: 1,
                maxLines: 5,
                maxLength: 5000,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Write a message...',
                  counterText: '',
                  filled: true,
                  fillColor: _background,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(22),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              style: IconButton.styleFrom(
                backgroundColor: _primary,
                foregroundColor: Colors.white,
              ),
              onPressed: _isSending || _messageController.text.trim().isEmpty
                  ? null
                  : _sendMessage,
              icon: _isSending
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.send_rounded),
              tooltip: 'Send message',
            ),
          ],
        ),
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
        title: Row(
          children: [
            CircleAvatar(
              backgroundColor: const Color(0xFFE8EDFF),
              child: Text(
                _initial(_otherUser.fullName),
                style: const TextStyle(
                  color: _primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _otherUser.fullName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    '@${_otherUser.username}',
                    style: const TextStyle(fontSize: 12, color: _muted),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh messages',
            onPressed: () {
              unawaited(_socketService.connect());
              unawaited(_loadMessages());
            },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(child: _buildHistory()),
          _buildComposer(),
        ],
      ),
    );
  }
}
