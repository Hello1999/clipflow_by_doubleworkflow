import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:clipflow/core/lan/lan_beacon.dart';
import 'package:clipflow/core/lan/lan_peer.dart';

void main() {
  group('parseDatagram', () {
    final validPayload = utf8.encode(jsonEncode({
      'deviceId': 'peer-1',
      'name': 'Peer Mac',
      'platform': 'macos',
      'httpPort': 47778,
    }));

    test('parses valid datagram into LanPeer', () {
      final peer = parseDatagram(validPayload, '192.168.1.5', 'self-id');
      expect(peer, isNotNull);
      expect(peer!.deviceId, 'peer-1');
      expect(peer.ip, '192.168.1.5');
      expect(peer.httpPort, 47778);
      expect(peer.name, 'Peer Mac');
    });

    test('returns null when deviceId matches own id (ignore self)', () {
      final peer = parseDatagram(validPayload, '192.168.1.5', 'peer-1');
      expect(peer, isNull);
    });

    test('returns null for malformed JSON', () {
      final peer = parseDatagram(utf8.encode('not json at all'), '192.168.1.5', 'self');
      expect(peer, isNull);
    });

    test('returns null when deviceId field is missing', () {
      final payload = utf8.encode(jsonEncode({'name': 'No ID'}));
      final peer = parseDatagram(payload, '192.168.1.5', 'self');
      expect(peer, isNull);
    });

    test('uses kLanHttpPort as fallback when httpPort missing in payload', () {
      final payload = utf8.encode(jsonEncode({
        'deviceId': 'p',
        'name': 'N',
        'platform': 'macos',
      }));
      final peer = parseDatagram(payload, '192.168.1.5', 'self');
      expect(peer!.httpPort, kLanHttpPort);
    });
  });
}
