import 'dart:async';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

class ClipEvent {
  final String clipId;
  final String content;
  ClipEvent({required this.clipId, required this.content});
}

typedef ClipReader = Future<String?> Function();
typedef ClipWriter = Future<void> Function(String text);

class ClipboardService {
  final ClipReader _read;
  final ClipWriter _write;

  final _controller = StreamController<ClipEvent>.broadcast(sync: true);
  Stream<ClipEvent> get onClip => _controller.stream;

  Timer? _timer;
  String? _lastContent;
  static const _uuid = Uuid();

  ClipboardService({ClipReader? read, ClipWriter? write})
      : _read = read ?? _defaultRead,
        _write = write ?? _defaultWrite;

  static Future<String?> _defaultRead() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    return data?.text;
  }

  static Future<void> _defaultWrite(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
  }

  void start() {
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => poll());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    if (!_controller.isClosed) _controller.close();
  }

  /// 将对等设备发来的内容写入剪贴板，更新 _lastContent 防止回环推送。
  Future<void> setFromPeer(String text, String clipId) async {
    _lastContent = text;
    await _write(text);
  }

  /// public 方便测试直接调用，不依赖 Timer。
  Future<void> poll() async {
    final text = await _read();
    if (text == null || text.isEmpty) return;
    if (text == _lastContent) return;
    _lastContent = text;
    _controller.add(ClipEvent(clipId: _uuid.v4(), content: text));
  }
}
