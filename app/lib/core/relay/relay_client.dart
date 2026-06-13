import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'relay_frame.dart';

export 'relay_frame.dart' show RelayFrame;

enum RelayStatus { disconnected, connecting, connected }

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

class RelayClient extends ChangeNotifier {
  final String ownDeviceId;
  final String? token;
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
    required this.token,
    String? wsBase,
    ConnectFn? connectFn,
  })  : _wsBase = wsBase ?? 'ws://localhost:8080',
        _connectFn = connectFn ?? _defaultConnect;

  Future<void> connect() async {
    if (_disposed) return;
    if (token == null) return; // 匿名模式不连接
    if (_status == RelayStatus.connecting) return;
    _setStatus(RelayStatus.connecting); // ← set BEFORE first await to avoid race
    await _sub?.cancel();
    _sub = null;
    await _conn?.close();
    _conn = null;
    try {
      final uri = Uri.parse(
          '$_wsBase/ws/relay?deviceId=$ownDeviceId&token=${Uri.encodeComponent(token!)}');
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

  void sendJson(String json) {
    if (_status != RelayStatus.connected || _disposed) return;
    _conn?.add(json);
  }

  void _onData(dynamic data) {
    if (data is! String) return;
    final frame = decodeFrame(data);
    if (frame != null && !_controller.isClosed) _controller.add(frame);
  }

  void _onDone() {
    if (_disposed) return;
    _setStatus(RelayStatus.disconnected);
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_disposed || token == null) return;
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
