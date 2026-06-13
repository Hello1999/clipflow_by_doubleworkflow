import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:clipflow/core/clipboard/clipboard_service.dart';

void main() {
  group('ClipboardService', () {
    test('emits ClipEvent on first non-empty poll', () async {
      final svc = ClipboardService(
        read: () async => 'hello',
        write: (_) async {},
        readImage: () async => null,
        writeImage: (_) async {},
      );
      final events = <ClipEvent>[];
      svc.onClip.listen(events.add);

      await svc.poll();

      expect(events, hasLength(1));
      expect(events.first.content, 'hello');
      expect(events.first.clipId, hasLength(36));
    });

    test('does not emit when content is unchanged on second poll', () async {
      final svc = ClipboardService(
        read: () async => 'same',
        write: (_) async {},
        readImage: () async => null,
        writeImage: (_) async {},
      );
      final events = <ClipEvent>[];
      svc.onClip.listen(events.add);

      await svc.poll();
      await svc.poll();

      expect(events, hasLength(1));
    });

    test('emits again when content changes', () async {
      var content = 'first';
      final svc = ClipboardService(
        read: () async => content,
        write: (_) async {},
        readImage: () async => null,
        writeImage: (_) async {},
      );
      final events = <ClipEvent>[];
      svc.onClip.listen(events.add);

      await svc.poll();
      content = 'second';
      await svc.poll();

      expect(events, hasLength(2));
      expect(events.last.content, 'second');
    });

    test('does not emit when content is empty string', () async {
      final svc = ClipboardService(
        read: () async => '',
        write: (_) async {},
        readImage: () async => null,
        writeImage: (_) async {},
      );
      final events = <ClipEvent>[];
      svc.onClip.listen(events.add);

      await svc.poll();

      expect(events, isEmpty);
    });

    test('setFromPeer prevents re-emission of peer content on next poll', () async {
      var content = 'initial';
      final svc = ClipboardService(
        read: () async => content,
        write: (_) async {},
        readImage: () async => null,
        writeImage: (_) async {},
      );
      final events = <ClipEvent>[];
      svc.onClip.listen(events.add);

      await svc.poll(); // emits 'initial'

      content = 'from peer';
      await svc.setFromPeer('from peer', 'peer-clip-id');
      await svc.poll(); // _lastContent == 'from peer', no re-emit

      expect(events, hasLength(1));
    });

    test('poll() emits image ClipEvent when image is detected', () async {
      final imgBytes = Uint8List.fromList([1, 2, 3, 4]);
      final svc = ClipboardService(
        read: () async => null,
        write: (_) async {},
        readImage: () async => imgBytes,
        writeImage: (_) async {},
      );
      final events = <ClipEvent>[];
      svc.onClip.listen(events.add);

      await svc.poll();

      expect(events, hasLength(1));
      expect(events.first.isImage, isTrue);
      expect(events.first.imageBytes, equals(imgBytes));
    });

    test('poll() does not re-emit same image on consecutive polls', () async {
      final imgBytes = Uint8List.fromList([1, 2, 3, 4]);
      final svc = ClipboardService(
        read: () async => null,
        write: (_) async {},
        readImage: () async => imgBytes,
        writeImage: (_) async {},
      );
      final events = <ClipEvent>[];
      svc.onClip.listen(events.add);

      await svc.poll();
      await svc.poll();

      expect(events, hasLength(1));
    });

    test('setImageFromPeer() updates fingerprint to prevent re-emission', () async {
      final imgBytes = Uint8List.fromList([5, 6, 7, 8]);
      final svc = ClipboardService(
        read: () async => null,
        write: (_) async {},
        readImage: () async => imgBytes,
        writeImage: (_) async {},
      );
      final events = <ClipEvent>[];
      svc.onClip.listen(events.add);

      await svc.setImageFromPeer(imgBytes, 'peer-clip-id');
      await svc.poll();

      expect(events, isEmpty);
    });

    test('poll() falls through to text detection when no image present', () async {
      final svc = ClipboardService(
        read: () async => 'hello text',
        write: (_) async {},
        readImage: () async => null,
        writeImage: (_) async {},
      );
      final events = <ClipEvent>[];
      svc.onClip.listen(events.add);

      await svc.poll();

      expect(events, hasLength(1));
      expect(events.first.isImage, isFalse);
      expect(events.first.content, 'hello text');
    });
  });
}
