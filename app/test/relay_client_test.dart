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
      final client = RelayClient(ownDeviceId: 'dev', token: 'tok');
      expect(client.status, RelayStatus.disconnected);
      client.dispose();
    });

    test('connect() with null token stays disconnected', () async {
      var connectCount = 0;
      final client = RelayClient(
        ownDeviceId: 'dev',
        token: null,
        connectFn: (_) async { connectCount++; return _fakeConn(); },
      );
      await client.connect();
      expect(connectCount, 0);
      expect(client.status, RelayStatus.disconnected);
      client.dispose();
    });

    test('connect() with token transitions to connected and URI contains token', () async {
      Uri? capturedUri;
      final incoming = StreamController<dynamic>(sync: true);
      final client = RelayClient(
        ownDeviceId: 'my-device',
        token: 'jwt-abc',
        wsBase: 'ws://localhost:8080',
        connectFn: (uri) async {
          capturedUri = uri;
          return _fakeConn(incoming: incoming);
        },
      );
      await client.connect();
      expect(client.status, RelayStatus.connected);
      expect(capturedUri?.queryParameters['deviceId'], 'my-device');
      expect(capturedUri?.queryParameters['token'], 'jwt-abc');
      client.dispose();
      await incoming.close();
    });

    test('incoming JSON string is dispatched as RelayFrame', () async {
      final incoming = StreamController<dynamic>(sync: true);
      final frames = <RelayFrame>[];
      final client = RelayClient(
        ownDeviceId: 'dev',
        token: 'tok',
        connectFn: (_) async => _fakeConn(incoming: incoming),
      );
      client.frames.listen(frames.add);
      await client.connect();

      incoming.add(jsonEncode({
        'type': 'clip',
        'from': 'peer-1',
        'payload': 'hello',
        'clipId': 'c1',
        'ts': 0,
      }));

      expect(frames, hasLength(1));
      expect(frames.first.type, 'clip');
      expect(frames.first.from, 'peer-1');
      expect(frames.first.payload, 'hello');
      client.dispose();
      await incoming.close();
    });

    test('sendJson() puts JSON string into connection', () async {
      final sent = <dynamic>[];
      final incoming = StreamController<dynamic>(sync: true);
      final client = RelayClient(
        ownDeviceId: 'dev',
        token: 'tok',
        connectFn: (_) async => _fakeConn(incoming: incoming, outgoing: sent),
      );
      await client.connect();
      client.sendJson('{"type":"clip","payload":"hi"}');

      expect(sent, hasLength(1));
      expect(sent.first, '{"type":"clip","payload":"hi"}');
      client.dispose();
      await incoming.close();
    });

    test('stream close triggers reconnect after backoff', () async {
      var connectCount = 0;
      StreamController<dynamic>? currentIncoming;

      final client = RelayClient(
        ownDeviceId: 'dev',
        token: 'tok',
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

      await currentIncoming!.close();
      expect(client.status, RelayStatus.disconnected);

      await Future.delayed(const Duration(milliseconds: 1100));
      expect(connectCount, 2);
      expect(client.status, RelayStatus.connected);

      client.dispose();
    });

    test('connect() after dispose() is a no-op', () async {
      var connectCount = 0;
      final client = RelayClient(
        ownDeviceId: 'dev',
        token: 'tok',
        connectFn: (_) async { connectCount++; return _fakeConn(); },
      );
      client.dispose();
      await client.connect();
      expect(connectCount, 0);
      expect(client.status, RelayStatus.disconnected);
    });

    test('connect() failure schedules reconnect', () async {
      var connectCount = 0;
      final client = RelayClient(
        ownDeviceId: 'dev',
        token: 'tok',
        connectFn: (_) async {
          connectCount++;
          throw Exception('connection refused');
        },
      );
      await client.connect();
      expect(client.status, RelayStatus.disconnected);
      expect(connectCount, 1);
      // Wait for backoff reconnect (1 second)
      await Future.delayed(const Duration(milliseconds: 1100));
      expect(connectCount, 2);
      client.dispose();
    });
  });
}
