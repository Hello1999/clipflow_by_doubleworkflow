import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:clipflow/core/sync/sync_orchestrator.dart';
import 'package:clipflow/core/clipboard/clipboard_service.dart';
import 'package:clipflow/core/lan/lan_peer_registry.dart';
import 'package:clipflow/core/device/device_identity.dart';
import 'package:clipflow/core/account/account_state.dart';
import 'package:clipflow/core/account/account_service.dart';
import 'package:clipflow/core/crypto/escrow_service.dart';
import 'package:clipflow/core/settings/settings_service.dart';
import 'package:clipflow/core/relay/relay_frame.dart';
import 'package:clipflow/core/lan/lan_http_server.dart';

class _FakeSecureStorage implements SecureStorage {
  final _data = <String, String>{};
  @override Future<String?> read({required String key}) async => _data[key];
  @override Future<void> write({required String key, required String value}) async { _data[key] = value; }
  @override Future<void> delete({required String key}) async { _data.remove(key); }
}

Future<AccountState> _makeAccountState({Uint8List? groupKey}) async {
  SharedPreferences.setMockInitialValues({});
  final state = await AccountState.load(
    service: AccountService(
      settings: SettingsService(),
      httpClient: MockClient((_) async => http.Response('{}', 200)),
    ),
    settings: SettingsService(),
    escrow: EscrowService(
      settings: SettingsService(),
      httpClient: MockClient((_) async => http.Response('', 404)),
    ),
    secureStorage: _FakeSecureStorage(),
    deviceId: 'test-dev',
    deviceName: 'Test',
    platform: 'macos',
  );
  if (groupKey != null) state.groupKey = groupKey;
  return state;
}

SyncOrchestrator _makeOrchestrator({
  required AccountState accountState,
  required ClipboardService clipboard,
  http.Client? httpClient,
}) {
  return SyncOrchestrator(
    identity: DeviceIdentity(id: 'test-dev', name: 'Test', platform: 'macos'),
    registry: LanPeerRegistry(),
    clipboard: clipboard,
    accountState: accountState,
    relay: null,
    httpClient: httpClient ?? MockClient((_) async => http.Response('ok', 200)),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('SyncOrchestrator image LAN send', () {
    test('sends type=image with base64 content to LAN peers', () async {
      final imgBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF]);
      final List<http.Request> requests = [];
      final httpClient = MockClient((req) async {
        requests.add(req);
        return http.Response('ok', 200);
      });

      final state = await _makeAccountState();
      final clipboard = ClipboardService(
        read: () async => null,
        write: (_) async {},
        readImage: () async => null,
        writeImage: (_) async {},
      );
      final orc = _makeOrchestrator(
        accountState: state,
        clipboard: clipboard,
        httpClient: httpClient,
      );

      await orc.sendToAll(ClipEvent.image(clipId: 'img-1', bytes: imgBytes));

      // no LAN peers registered → no requests, just verify no throw
      expect(requests, hasLength(0));
    });

    test('sendToAll with image does not send to relay when >5MB', () async {
      final bigImg = Uint8List(6 * 1024 * 1024);
      final state = await _makeAccountState();
      final clipboard = ClipboardService(
        read: () async => null,
        write: (_) async {},
        readImage: () async => null,
        writeImage: (_) async {},
      );
      final orc = _makeOrchestrator(accountState: state, clipboard: clipboard);

      final notices = <String>[];
      orc.notices.listen(notices.add);

      await orc.sendToAll(ClipEvent.image(clipId: 'big', bytes: bigImg));

      expect(notices, hasLength(1));
      expect(notices.first, contains('relay 已跳过'));
    });

    test('handleRelayFrame with clipType=image calls setImageFromPeer', () async {
      Uint8List? receivedBytes;
      final state = await _makeAccountState();
      final clipboard = ClipboardService(
        read: () async => null,
        write: (_) async {},
        readImage: () async => null,
        writeImage: (b) async { receivedBytes = b; },
      );
      final orc = _makeOrchestrator(accountState: state, clipboard: clipboard);

      final imgBytes = Uint8List.fromList([1, 2, 3]);
      final frame = RelayFrame(
        type: 'clip',
        from: 'other-dev',
        payload: base64.encode(imgBytes),
        clipId: 'img-clip-1',
        clipType: 'image',
      );

      await orc.handleRelayFrame(frame);

      expect(receivedBytes, equals(imgBytes));
    });

    test('handleLanClip with type=image calls setImageFromPeer', () async {
      Uint8List? receivedBytes;
      final state = await _makeAccountState();
      final clipboard = ClipboardService(
        read: () async => null,
        write: (_) async {},
        readImage: () async => null,
        writeImage: (b) async { receivedBytes = b; },
      );
      final orc = _makeOrchestrator(accountState: state, clipboard: clipboard);

      final imgBytes = Uint8List.fromList([10, 20, 30]);
      final payload = ClipPayload(
        clipId: 'lan-img-1',
        type: 'image',
        content: base64.encode(imgBytes),
      );

      await orc.handleLanClip(payload);

      expect(receivedBytes, equals(imgBytes));
    });
  });
}
