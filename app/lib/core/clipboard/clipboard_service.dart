import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:super_clipboard/super_clipboard.dart';
import 'package:uuid/uuid.dart';

class ClipEvent {
  final String clipId;
  final String content;        // '' for image events
  final Uint8List? imageBytes; // null for text events
  bool get isImage => imageBytes != null;

  ClipEvent({required this.clipId, required this.content, this.imageBytes});

  factory ClipEvent.text({required String clipId, required String text}) =>
      ClipEvent(clipId: clipId, content: text);

  factory ClipEvent.image({required String clipId, required Uint8List bytes}) =>
      ClipEvent(clipId: clipId, content: '', imageBytes: bytes);
}

typedef ClipReader = Future<String?> Function();
typedef ClipWriter = Future<void> Function(String text);
typedef ImageClipReader = Future<Uint8List?> Function();
typedef ImageClipWriter = Future<void> Function(Uint8List bytes);

class ClipboardService {
  final ClipReader _read;
  final ClipWriter _write;
  final ImageClipReader _readImage;
  final ImageClipWriter _writeImage;

  final _controller = StreamController<ClipEvent>.broadcast(sync: true);
  Stream<ClipEvent> get onClip => _controller.stream;

  Timer? _timer;
  String? _lastContent;
  int? _lastImageFingerprint;
  static const _uuid = Uuid();

  ClipboardService({
    ClipReader? read,
    ClipWriter? write,
    ImageClipReader? readImage,
    ImageClipWriter? writeImage,
  })  : _read = read ?? _defaultRead,
        _write = write ?? _defaultWrite,
        _readImage = readImage ?? _defaultReadImage,
        _writeImage = writeImage ?? _defaultWriteImage;

  static Future<String?> _defaultRead() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    return data?.text;
  }

  static Future<void> _defaultWrite(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
  }

  static Future<Uint8List?> _defaultReadImage() async {
    final clipboard = SystemClipboard.instance;
    if (clipboard == null) return null;
    final reader = await clipboard.read();
    for (final item in reader.items) {
      for (final fmt in [Formats.png, Formats.jpeg]) {
        if (item.canProvide(fmt)) {
          final completer = Completer<Uint8List?>();
          final progress = item.getFile(
            fmt,
            (file) async {
              try {
                completer.complete(await file.readAll());
              } catch (e) {
                completer.complete(null);
              }
            },
            onError: (_) => completer.complete(null),
          );
          if (progress == null) continue;
          return await completer.future;
        }
      }
    }
    return null;
  }

  static Future<void> _defaultWriteImage(Uint8List bytes) async {
    final clipboard = SystemClipboard.instance;
    if (clipboard == null) return;
    final item = DataWriterItem()..add(Formats.png(bytes));
    await clipboard.write([item]);
  }

  static int _imageFingerprint(Uint8List b) {
    int h = b.length;
    final n = b.length.clamp(0, 64);
    for (var i = 0; i < n; i++) h = h * 31 + b[i];
    return h;
  }

  void start() {
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => poll());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    if (!_controller.isClosed) _controller.close();
  }

  Future<void> setFromPeer(String text, String clipId) async {
    _lastContent = text;
    await _write(text);
  }

  Future<void> setImageFromPeer(Uint8List bytes, String clipId) async {
    _lastImageFingerprint = _imageFingerprint(bytes);
    await _writeImage(bytes);
  }

  Future<void> poll() async {
    // 1. 检查图片（优先）
    final imgBytes = await _readImage();
    if (imgBytes != null && imgBytes.isNotEmpty) {
      final fp = _imageFingerprint(imgBytes);
      if (fp != _lastImageFingerprint) {
        _lastImageFingerprint = fp;
        _controller.add(ClipEvent.image(clipId: _uuid.v4(), bytes: imgBytes));
      }
      return;
    }
    // 2. 检查文字
    final text = await _read();
    if (text == null || text.isEmpty) return;
    if (text == _lastContent) return;
    _lastContent = text;
    _controller.add(ClipEvent.text(clipId: _uuid.v4(), text: text));
  }
}
