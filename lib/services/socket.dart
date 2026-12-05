import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:web_socket_channel/web_socket_channel.dart';

enum SocketStatus { connecting, open, reconnecting, closed, failed }

/// JSON WebSocket with automatic reconnection (exponential backoff) and a
/// heartbeat. The URL is rebuilt on every attempt so a refreshed access token
/// is picked up after a reconnect.
class JsonSocket {
  JsonSocket(this._urlBuilder);

  final Future<Uri> Function() _urlBuilder;
  final _messages = StreamController<Map<String, dynamic>>.broadcast();
  final _status = StreamController<SocketStatus>.broadcast();

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _heartbeat;
  Timer? _retryTimer;
  int _attempt = 0;
  bool _closed = false;
  SocketStatus _current = SocketStatus.connecting;

  Stream<Map<String, dynamic>> get messages => _messages.stream;
  Stream<SocketStatus> get status => _status.stream;
  SocketStatus get current => _current;

  /// Close codes the server uses for "don't retry" (auth / permission).
  static const fatalCodes = {4401, 4403};

  void _setStatus(SocketStatus s) {
    _current = s;
    if (!_status.isClosed) _status.add(s);
  }

  Future<void> connect() async {
    _closed = false;
    await _open();
  }

  Future<void> _open() async {
    if (_closed) return;
    _setStatus(_attempt == 0 ? SocketStatus.connecting : SocketStatus.reconnecting);
    try {
      final uri = await _urlBuilder();
      final channel = WebSocketChannel.connect(uri);
      await channel.ready.timeout(const Duration(seconds: 10));
      if (_closed) {
        await channel.sink.close();
        return;
      }
      _channel = channel;
      _attempt = 0;
      _setStatus(SocketStatus.open);
      _sub = channel.stream.listen(
        (data) {
          if (data is! String) return;
          try {
            final decoded = jsonDecode(data);
            if (decoded is Map<String, dynamic>) _messages.add(decoded);
          } on FormatException {
            // ignore malformed frames
          }
        },
        onDone: () => _onDrop(channel.closeCode),
        onError: (_) => _onDrop(channel.closeCode),
        cancelOnError: true,
      );
      _heartbeat?.cancel();
      _heartbeat = Timer.periodic(const Duration(seconds: 20), (_) => send({'type': 'ping', 't': DateTime.now().millisecondsSinceEpoch}));
    } catch (_) {
      _scheduleRetry();
    }
  }

  void _onDrop(int? code) {
    _heartbeat?.cancel();
    _sub?.cancel();
    _channel = null;
    if (_closed) return;
    if (code != null && fatalCodes.contains(code)) {
      _setStatus(SocketStatus.failed);
      return;
    }
    _scheduleRetry();
  }

  void _scheduleRetry() {
    if (_closed) return;
    _attempt++;
    _setStatus(SocketStatus.reconnecting);
    final delay = Duration(milliseconds: math.min(10000, 500 * math.pow(2, math.min(_attempt, 5)).toInt()));
    _retryTimer?.cancel();
    _retryTimer = Timer(delay, _open);
  }

  bool send(Map<String, dynamic> message) {
    final ch = _channel;
    if (ch == null) return false;
    ch.sink.add(jsonEncode(message));
    return true;
  }

  Future<void> close() async {
    _closed = true;
    _retryTimer?.cancel();
    _heartbeat?.cancel();
    await _sub?.cancel();
    await _channel?.sink.close();
    _channel = null;
    _setStatus(SocketStatus.closed);
    await _messages.close();
    await _status.close();
  }
}
