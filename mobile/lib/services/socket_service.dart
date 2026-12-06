import '../core/config/api_config.dart';

import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../models/message.dart';
import '../models/notification.dart';

class SocketService {
  SocketService({
    required this.getToken,
    required this.onChanged,
    this.onSessionEnded,
    this.onConnected,
    this.onConversationChanged,
    this.onNewMessage,
    this.onMessagesRead,
    this.onNewNotification,
    this.onNotificationChanged,
    this.onRatingChanged,
  });

  final Future<String?> Function() getToken;

  final void Function(String projectId, bool likes, bool comments) onChanged;

  final void Function(String code, String message)? onSessionEnded;

  // Connection and reconnection callback.
  final VoidCallback? onConnected;

  // Chat callbacks.
  final void Function(String conversationId)? onConversationChanged;

  final void Function(String conversationId, ChatMessage message)? onNewMessage;

  final void Function(
    String conversationId,
    String readerId,
    String messageId,
    DateTime readAt,
  )?
  onMessagesRead;

  // Notification callbacks.
  final void Function(AppNotification notification)? onNewNotification;

  final VoidCallback? onNotificationChanged;

  // Rating callback.
  final void Function(String projectId, String recipientId)? onRatingChanged;

  static const String _serverUrl = ApiConfig.serverUrl;

  static final Set<SocketService> _active = {};

  static const Set<String> _terminalAuthCodes = {
    'AUTH_TOKEN_REQUIRED',
    'INVALID_AUTH_TOKEN',
    'USER_NOT_FOUND',
    'EMAIL_VERIFICATION_REQUIRED',
    'TOKEN_EXPIRED',
    'SESSION_REVOKED',
  };

  io.Socket? _socket;

  Set<String> _rooms = {};

  bool _closed = false;
  bool _starting = false;
  bool _sessionEnded = false;
  bool _privateEventsEnabled = false;

  bool get isConnected =>
      !_closed && !_sessionEnded && (_socket?.connected ?? false);

  // Start a connection for private events without requiring
  // membership in any project room.
  Future<void> connect() async {
    if (_closed || _sessionEnded) return;

    _privateEventsEnabled = true;

    await _ensureConnection();
  }

  // Join or leave rooms according to the current projects.
  Future<void> setProjects(Iterable<String> ids) async {
    if (_closed || _sessionEnded) return;

    final next = ids.where((id) => id.isNotEmpty && id == id.trim()).toSet();

    final socket = _socket;

    if (socket != null && socket.connected) {
      for (final id in _rooms.difference(next)) {
        socket.emit('project:leave', id);
      }

      for (final id in next.difference(_rooms)) {
        socket.emit('project:join', id);
      }
    }

    _rooms = next;

    await _ensureConnection();
  }

  // Initialize the connection when project rooms or private
  // real-time events are required.
  Future<void> _ensureConnection() async {
    if (_closed ||
        _sessionEnded ||
        _socket != null ||
        _starting ||
        (!_privateEventsEnabled && _rooms.isEmpty)) {
      return;
    }

    _starting = true;
    _active.add(this);

    try {
      final token = await getToken();

      if (_closed ||
          _sessionEnded ||
          (!_privateEventsEnabled && _rooms.isEmpty)) {
        return;
      }

      if (token == null || token.trim().isEmpty) {
        _endSession('AUTH_TOKEN_REQUIRED', 'Please sign in to continue.');

        return;
      }

      // Create an authenticated Socket.IO connection.
      final client = io.io(
        _serverUrl,
        io.OptionBuilder()
            .setTransports(['websocket'])
            .disableAutoConnect()
            .enableForceNew()
            .setAuth({'token': token.trim()})
            .build(),
      );

      _socket = client;

      // Restore project rooms after connecting or reconnecting.
      client.onConnect((_) {
        if (!_isCurrentSocket(client)) return;

        for (final id in _rooms) {
          client.emit('project:join', id);
        }

        debugPrint('SkillSync socket connected.');

        onConnected?.call();
      });

      // Refresh project data after joining a room.
      client.on('project:joined', (data) {
        if (!_isCurrentSocket(client)) return;

        _event(data, true, true);
      });

      // Real-time project likes.
      client.on('project:likes:changed', (data) {
        if (!_isCurrentSocket(client)) return;

        _event(data, true, false);
      });

      // Real-time project comments.
      client.on('project:comments:changed', (data) {
        if (!_isCurrentSocket(client)) return;

        _event(data, false, true);
      });

      // Real-time conversation changes.
      client.on('chat:conversation:changed', (data) {
        if (!_isCurrentSocket(client)) return;

        _handleConversationChanged(data);
      });

      // Real-time incoming messages.
      client.on('chat:message:new', (data) {
        if (!_isCurrentSocket(client)) return;

        _handleNewMessage(data);
      });

      // Real-time message read receipts.
      client.on('chat:messages:read', (data) {
        if (!_isCurrentSocket(client)) return;

        _handleMessagesRead(data);
      });

      // Real-time incoming notifications.
      client.on('notification:new', (data) {
        if (!_isCurrentSocket(client)) return;

        _handleNewNotification(data);
      });

      // Notification read-status and deletion changes.
      client.on('notification:changed', (_) {
        if (!_isCurrentSocket(client)) return;

        onNotificationChanged?.call();
      });

      // Real-time collaborator rating changes.
      client.on('rating:changed', (data) {
        if (!_isCurrentSocket(client)) return;

        _handleRatingChanged(data);
      });

      // Handle authentication and connection errors.
      client.onConnectError((error) {
        if (!_isCurrentSocket(client)) return;

        _handleConnectError(client, error);
      });

      // Handle session termination from the backend.
      client.on('auth:session-ended', (data) {
        if (!_isCurrentSocket(client)) return;

        final code = _extractErrorCode(data) ?? 'SESSION_REVOKED';

        final message =
            _extractErrorMessage(data) ??
            'Your session is no longer authorized.';

        _endSession(code, message);
      });

      // Handle server-forced and network disconnections.
      client.onDisconnect((reason) {
        if (!_isCurrentSocket(client)) return;

        debugPrint('SkillSync socket disconnected: $reason');

        // Socket.IO does not automatically reconnect
        // after an explicit server disconnection.
        if (reason == 'io server disconnect') {
          _endSession('SESSION_REVOKED', 'Your real-time session has ended.');

          return;
        }

        // Ordinary network interruptions are handled
        // by Socket.IO automatic reconnection.
      });

      // Handle project room errors.
      client.on('project:error', (data) {
        if (!_isCurrentSocket(client)) return;

        final message =
            _extractErrorMessage(data) ??
            'Unable to process project room operation.';

        debugPrint('SkillSync project socket error: $message');
      });

      client.connect();
    } catch (_) {
      _releaseSocket();

      debugPrint('Unable to initialize SkillSync socket connection.');
    } finally {
      _starting = false;

      if (_socket == null) {
        _active.remove(this);
      }
    }
  }

  // Ensure an event belongs to the current active socket.
  bool _isCurrentSocket(io.Socket client) {
    return !_closed && !_sessionEnded && identical(_socket, client);
  }

  // Handle conversation list changes.
  void _handleConversationChanged(dynamic data) {
    if (onConversationChanged == null || data is! Map) {
      return;
    }

    final conversationId = data['conversationId'];

    if (conversationId is String && conversationId.isNotEmpty) {
      onConversationChanged?.call(conversationId);
    }
  }

  // Parse and forward a new private message.
  void _handleNewMessage(dynamic data) {
    if (onNewMessage == null || data is! Map) return;

    final conversationId = data['conversationId'];
    final messageData = data['message'];

    if (conversationId is! String ||
        conversationId.isEmpty ||
        messageData is! Map) {
      return;
    }

    try {
      final message = ChatMessage.fromJson(
        Map<String, dynamic>.from(messageData),
      );

      if (message.conversationId != conversationId) {
        return;
      }

      onNewMessage?.call(conversationId, message);
    } catch (error) {
      debugPrint('Invalid chat message event: $error');
    }
  }

  // Parse and forward message read receipts.
  void _handleMessagesRead(dynamic data) {
    if (onMessagesRead == null || data is! Map) return;

    final conversationId = data['conversationId'];
    final readerId = data['readerId'];
    final messageId = data['messageId'];
    final readAtValue = data['readAt'];

    if (conversationId is! String ||
        readerId is! String ||
        messageId is! String ||
        readAtValue is! String ||
        conversationId.isEmpty ||
        readerId.isEmpty ||
        messageId.isEmpty) {
      return;
    }

    final readAt = DateTime.tryParse(readAtValue);

    if (readAt == null) return;

    onMessagesRead?.call(conversationId, readerId, messageId, readAt);
  }

  // Parse and forward a newly created notification.
  void _handleNewNotification(dynamic data) {
    if (onNewNotification == null || data is! Map) {
      return;
    }

    final notificationData = data['notification'];

    if (notificationData is! Map) return;

    try {
      final notification = AppNotification.fromJson(
        Map<String, dynamic>.from(notificationData),
      );

      onNewNotification?.call(notification);
    } catch (error) {
      debugPrint('Invalid notification event: $error');
    }
  }

  // Forward collaborator rating changes.
  void _handleRatingChanged(dynamic data) {
    if (onRatingChanged == null || data is! Map) return;

    final projectId = data['projectId'];
    final recipientId = data['recipientId'];

    if (projectId is String &&
        recipientId is String &&
        projectId.isNotEmpty &&
        recipientId.isNotEmpty) {
      onRatingChanged?.call(projectId, recipientId);
    }
  }

  // Extract a machine-readable authentication error code.
  String? _extractErrorCode(dynamic error) {
    if (error is Map) {
      final code = error['code'];

      if (code is String && code.isNotEmpty) {
        return code;
      }

      final data = error['data'];

      if (data is Map) {
        final nestedCode = data['code'];

        if (nestedCode is String && nestedCode.isNotEmpty) {
          return nestedCode;
        }
      }
    }

    return null;
  }

  // Extract an error message from the server response.
  String? _extractErrorMessage(dynamic error) {
    if (error is String && error.trim().isNotEmpty) {
      return error;
    }

    if (error is Map) {
      final message = error['message'];

      if (message is String && message.trim().isNotEmpty) {
        return message;
      }
    }

    return null;
  }

  // Handle authentication and connection failures.
  void _handleConnectError(io.Socket client, dynamic error) {
    var code = _extractErrorCode(error);

    final message =
        _extractErrorMessage(error) ??
        'Unable to establish a real-time connection.';

    final normalizedMessage = message.toLowerCase();

    // Support clients that expose only the error message.
    if (code == null) {
      if (normalizedMessage.contains('verify your email')) {
        code = 'EMAIL_VERIFICATION_REQUIRED';
      } else if (normalizedMessage.contains('invalid or expired') ||
          normalizedMessage.contains('token has expired')) {
        code = 'INVALID_AUTH_TOKEN';
      } else if (normalizedMessage.contains('token is required')) {
        code = 'AUTH_TOKEN_REQUIRED';
      } else if (normalizedMessage.contains('account no longer exists')) {
        code = 'USER_NOT_FOUND';
      } else if (normalizedMessage.contains('unable to authenticate')) {
        code = 'AUTHENTICATION_ERROR';
      }
    }

    // Do not reconnect using a rejected authentication token.
    if (code != null && _terminalAuthCodes.contains(code)) {
      _endSession(code, message);
      return;
    }

    // Allow a later connect or setProjects call to retry
    // when the rejected connection cannot reconnect.
    if (code == 'AUTHENTICATION_ERROR' || !client.active) {
      _releaseSocket();
    }

    debugPrint('SkillSync socket connection error: $message');
  }

  // Terminate this service's unauthorized real-time session.
  void _endSession(String code, String message) {
    if (_closed || _sessionEnded) return;

    _sessionEnded = true;

    _releaseSocket();

    debugPrint('SkillSync socket session ended: $code');

    // Preserve the JWT for email verification when required.
    onSessionEnded?.call(code, message);
  }

  // Forward relevant project events to the connected screen.
  void _event(dynamic data, bool likes, bool comments) {
    if (_closed || _sessionEnded || data is! Map) return;

    final id = data['projectId'];

    if (id is String && _rooms.contains(id)) {
      onChanged(id, likes, comments);
    }
  }

  // Release the current socket without closing the service.
  void _releaseSocket() {
    final socket = _socket;

    // Prevent stale callbacks from affecting a replacement.
    _socket = null;

    _active.remove(this);

    socket?.dispose();
  }

  // Disconnect and release all resources.
  void dispose() {
    if (_closed) return;

    _closed = true;
    _privateEventsEnabled = false;

    _releaseSocket();

    _rooms.clear();
  }

  // Disconnect all active sockets during logout,
  // account changes or other authentication transitions.
  static void disconnectAll() {
    for (final service in _active.toList()) {
      service.dispose();
    }
  }
}
