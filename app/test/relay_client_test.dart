import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:clipflow/core/relay/relay_client.dart';
import 'package:clipflow/core/relay/relay_frame.dart';

RelayConnection _fakeConn({
  StreamController<dynamic>? incoming,
  List<dynamic>? outgoing,
}) {
  final ctrl = incoming ?? StreamController<dynamic>(sync: true);
  final sent = outgoing ?? [];
  return RelayConnection(
    stream: ctrl.stream,
    add: sent.add,
    close: () async {},
  );
}

void main() {
  group('RelayClient', () {
    test('initial status is disconnected', () {
      final client = RelayClient(ownDeviceId: 'test');
      expect(client.status, RelayStatus.disconnected);
      client.dispose();
    });

    test('connect() transitions to connected', () async {
      final incoming = StreamController<dynamic>(sync: true);
      final client = RelayClient(
        ownDeviceId: 'test',
        connectFn: (_) async => _fakeConn(incoming: incoming),
      );
      await client.connect();
      expect(client.status, RelayStatus.connected);
      client.dispose();
      await incoming.close();
    });

    test('incoming frame is dispatched to frames stream', () async {
      final incoming = StreamController<dynamic>(sync: true);
      final frames = <RelayFrame>[];
      final client = RelayClient(
        ownDeviceId: 'test',
        connectFn: (_) async => _fakeConn(incoming: incoming),
      );
      client.frames.listen(frames.add);
      await client.connect();

      final senderBytes = utf8.encode('peer-1');
      final payload = utf8.encode('hi');
      incoming.add([kContentTypeText, 0x00, senderBytes.length, ...senderBytes, ...payload]);

      expect(frames, hasLength(1));
      expect(frames.first.senderId, 'peer-1');
      expect(utf8.decode(frames.first.payload), 'hi');
      client.dispose();
      await incoming.close();
    });

    test('send() puts encoded bytes into connection', () async {
      final sent = <dynamic>[];
      final incoming = StreamController<dynamic>(sync: true);
      final client = RelayClient(
        ownDeviceId: 'test',
        connectFn: (_) async => _fakeConn(incoming: incoming, outgoing: sent),
      );
      await client.connect();
      client.send('target', kContentTypeText, utf8.encode('hello'));

      expect(sent, hasLength(1));
      final bytes = sent.first as List<int>;
      expect(bytes[0], kRelayVersion);
      expect(bytes[1], kContentTypeText);
      client.dispose();
      await incoming.close();
    });

    test('dispose() makes subsequent connect() a no-op', () async {
      var connectCount = 0;
      final client = RelayClient(
        ownDeviceId: 'test',
        connectFn: (_) async {
          connectCount++;
          return _fakeConn();
        },
      );
      await client.connect();
      expect(connectCount, 1);
      client.dispose();
      await client.connect();
      expect(connectCount, 1);
    });

    test('stream close triggers reconnect after backoff', () async {
      var connectCount = 0;
      StreamController<dynamic>? currentIncoming;

      final client = RelayClient(
        ownDeviceId: 'test',
        wsBase: 'ws://test',
        connectFn: (_) async {
          connectCount++;
          currentIncoming = StreamController<dynamic>(sync: true);
          return _fakeConn(incoming: currentIncoming);
        },
      );

      await client.connect();
      expect(connectCount, 1);
      expect(client.status, RelayStatus.connected);

      // 触发断线
      await currentIncoming!.close();
      expect(client.status, RelayStatus.disconnected);

      // 等待 backoff（1s），让 Timer 触发
      await Future.delayed(const Duration(milliseconds: 1100));
      expect(connectCount, 2);
      expect(client.status, RelayStatus.connected);

      client.dispose();
    });
  });
}
