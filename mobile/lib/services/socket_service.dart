import 'package:socket_io_client/socket_io_client.dart' as io;

class SocketService {
  SocketService({required this.getToken, required this.onChanged});

  final Future<String?> Function() getToken;

  final void Function(String projectId, bool likes, bool comments) onChanged;

  static const String _serverUrl = 'http://10.0.2.2:3000';

  static final Set<SocketService> _active = {};

  io.Socket? _socket;

  Set<String> _rooms = {};

  bool _closed = false;
  bool _starting = false;

  // Join or leave rooms according to the current projects.
  Future<void> setProjects(Iterable<String> ids) async {
    if (_closed) return;

    final next = ids.toSet();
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

    if (next.isEmpty || socket != null || _starting) {
      return;
    }

    _starting = true;
    _active.add(this);

    try {
      final token = await getToken();

      if (_closed || token == null || token.isEmpty) {
        return;
      }

      // Create an authenticated Socket.IO connection.
      final client = io.io(
        _serverUrl,
        io.OptionBuilder()
            .setTransports(['websocket'])
            .disableAutoConnect()
            .enableForceNew()
            .setAuth({'token': token})
            .build(),
      );

      _socket = client;

      // Join project rooms on connection or reconnection.
      client.onConnect((_) {
        if (_closed) return;

        for (final id in _rooms) {
          client.emit('project:join', id);
        }
      });

      // Refresh project data after joining a room.
      client.on('project:joined', (data) => _event(data, true, true));

      // Listen for real-time Like changes.
      client.on('project:likes:changed', (data) => _event(data, true, false));

      // Listen for real-time Comment changes.
      client.on(
        'project:comments:changed',
        (data) => _event(data, false, true),
      );

      client.connect();
    } catch (_) {
      _socket?.dispose();
      _socket = null;
    } finally {
      _starting = false;
    }
  }

  // Forward relevant events to the connected screen.
  void _event(dynamic data, bool likes, bool comments) {
    if (_closed || data is! Map) return;

    final id = data['projectId'];

    if (id is String && _rooms.contains(id)) {
      onChanged(id, likes, comments);
    }
  }

  // Disconnect and release resources.
  void dispose() {
    _closed = true;

    _active.remove(this);

    _socket?.dispose();
    _socket = null;

    _rooms.clear();
  }

  // Disconnect all active sockets during logout.
  static void disconnectAll() {
    for (final service in _active.toList()) {
      service.dispose();
    }
  }
}
