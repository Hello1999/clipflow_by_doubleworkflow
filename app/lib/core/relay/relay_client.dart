import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'relay_frame.dart';

enum RelayStatus { disconnected, connecting, connected }

/// 对一条活跃 WebSocket 连接的薄包装，方便测试时注入假连接。
class RelayConnection {
  final Stream<dynamic> stream;
  final void Function(dynamic) add;
  final Future<void> Function() close;

  const RelayConnection({
    required this.stream,
    required this.add,
    required this.close,
  });
}

typedef ConnectFn = Future<RelayConnection> Function(Uri uri);

Future<RelayConnection> _defaultConnect(Uri uri) async {
  final ch = WebSocketChannel.connect(uri);
  await ch.ready;
  return RelayConnection(
    stream: ch.stream,
    add: ch.sink.add,
    close: () => ch.sink.close(),
  );
}

/// WebSocket relay 客户端。
/// 继承 ChangeNotifier 以便 LanState 监听 status 变化。
class RelayClient extends ChangeNotifier {
  final String ownDeviceId;
  final String _wsBase;
  final ConnectFn _connectFn;

  RelayStatus _status = RelayStatus.disconnected;
  RelayStatus get status => _status;

  final _controller = StreamController<RelayFrame>.broadcast(sync: true);
  Stream<RelayFrame> get frames => _controller.stream;

  RelayConnection? _conn;
  StreamSubscription? _sub;
  Timer? _reconnectTimer;
  int _backoffSeconds = 1;
  bool _disposed = false;

  RelayClient({
    required this.ownDeviceId,
    String? wsBase,
    ConnectFn? connectFn,
  })  : _wsBase = wsBase ?? 'ws://localhost:8080',
        _connectFn = connectFn ?? _defaultConnect;

  Future<void> connect() async {
    if (_disposed) return;
    if (_status == RelayStatus.connecting) return;
    await _sub?.cancel();
    _sub = null;
    await _conn?.close();
    _conn = null;
    _setStatus(RelayStatus.connecting);
    try {
      final uri = Uri.parse('$_wsBase/ws/relay?deviceId=$ownDeviceId');
      _conn = await _connectFn(uri);
      _setStatus(RelayStatus.connected);
      _backoffSeconds = 1;
      _sub = _conn!.stream.listen(
        _onData,
        onDone: _onDone,
        onError: (_) => _onDone(),
        cancelOnError: false,
      );
    } catch (_) {
      _setStatus(RelayStatus.disconnected);
      _scheduleReconnect();
    }
  }

  void send(String targetId, int contentType, List<int> payload) {
    if (_status != RelayStatus.connected || _disposed) return;
    _conn?.add(encodeFrame(targetId, contentType, payload));
  }

  void _onData(dynamic data) {
    List<int> bytes;
    if (data is List<int>) {
      bytes = data;
    } else if (data is String) {
      bytes = utf8.encode(data);
    } else {
      return;
    }
    final frame = decodeFrame(bytes);
    if (frame != null && !_controller.isClosed) _controller.add(frame);
  }

  void _onDone() {
    if (_disposed) return;
    _setStatus(RelayStatus.disconnected);
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_disposed) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: _backoffSeconds), connect);
    _backoffSeconds = (_backoffSeconds * 2).clamp(1, 30);
  }

  void _setStatus(RelayStatus s) {
    _status = s;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _reconnectTimer?.cancel();
    _sub?.cancel();
    _conn?.close();
    if (!_controller.isClosed) _controller.close();
    super.dispose();
  }
}
