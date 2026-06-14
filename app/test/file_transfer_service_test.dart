import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:clipflow/core/file/file_transfer_service.dart';
import 'package:clipflow/core/lan/lan_peer.dart';
import 'package:clipflow/core/lan/lan_peer_registry.dart';
import 'package:clipflow/core/device/device_identity.dart';
import 'package:clipflow/core/account/account_state.dart';
import 'package:clipflow/core/account/account_service.dart';
import 'package:clipflow/core/crypto/escrow_service.dart';
import 'package:clipflow/core/settings/settings_service.dart';
import 'package:clipflow/core/relay/relay_frame.dart';

class _FakeSecureStorage implements SecureStorage {
  final _data = <String, String>{};
  @override Future<String?> read({required String key}) async => _data[key];
  @override Future<void> write({required String key, required String value}) async { _data[key] = value; }
  @override Future<void> delete({required String key}) async { _data.remove(key); }
}

Future<AccountState> _makeAccountState() async {
  SharedPreferences.setMockInitialValues({});
  return AccountState.load(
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
    deviceId: 'my-dev',
    deviceName: 'My Mac',
    platform: 'macos',
  );
}

LanPeer _makePeer({String ip = '192.168.1.2'}) => LanPeer(
  deviceId: 'peer-dev',
  name: 'Peer Mac',
  platform: 'macos',
  ip: ip,
  httpPort: kLanHttpPort,
  lastSeen: DateTime.now(),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('FileTransferService', () {
    test('sendFile() sends POST /file-request with correct body via LAN', () async {
      final requests = <http.Request>[];
      final client = MockClient((req) async {
        requests.add(req);
        return http.Response('ok', 200);
      });
      final state = await _makeAccountState();
      final svc = FileTransferService(
        registry: LanPeerRegistry(),
        accountState: state,
        identity: DeviceIdentity(id: 'my-dev', name: 'My Mac', platform: 'macos'),
        httpClient: client,
        fileWriter: (_, __) async {},
      );

      final tmpFile = File('${Directory.systemTemp.path}/test_send.txt');
      await tmpFile.writeAsBytes([1, 2, 3]);

      await svc.sendFile(tmpFile, _makePeer());

      expect(requests, hasLength(1));
      expect(requests.first.url.path, '/file-request');
      final body = jsonDecode(requests.first.body) as Map<String, dynamic>;
      expect(body['fileName'], 'test_send.txt');
      expect(body['fileSize'], 3);
      expect(body['fromDeviceId'], 'my-dev');
      expect(body['fromDeviceName'], 'My Mac');
      expect(body['transferId'], isNotNull);

      await tmpFile.delete();
    });

    test('sendFile() falls back to relay when LAN request fails', () async {
      final client = MockClient((_) async => throw const SocketException('refused'));
      final state = await _makeAccountState();
      final sentFrames = <String>[];
      final svc = FileTransferService(
        registry: LanPeerRegistry(),
        accountState: state,
        identity: DeviceIdentity(id: 'my-dev', name: 'My Mac', platform: 'macos'),
        httpClient: client,
        fileWriter: (_, __) async {},
        testRelaySend: sentFrames.add,
      );

      final tmpFile = File('${Directory.systemTemp.path}/test_fallback.txt');
      await tmpFile.writeAsBytes([9]);
      await svc.sendFile(tmpFile, _makePeer());

      expect(sentFrames, hasLength(1));
      final frame = jsonDecode(sentFrames.first) as Map<String, dynamic>;
      expect(frame['type'], 'file_request');
      expect(frame['fileName'], 'test_fallback.txt');

      await tmpFile.delete();
    });

    test('onIncomingRequest() emits pending FileTransfer', () async {
      final state = await _makeAccountState();
      final svc = FileTransferService(
        registry: LanPeerRegistry(),
        accountState: state,
        identity: DeviceIdentity(id: 'my-dev', name: 'My Mac', platform: 'macos'),
        fileWriter: (_, __) async {},
      );

      final emitted = <FileTransfer>[];
      svc.transfers.listen(emitted.add);

      await svc.onIncomingRequest(
        FileTransferRequest(
          transferId: 'tid-1',
          fileName: 'doc.pdf',
          fileSize: 2048,
          fromDeviceId: 'peer-dev',
          fromDeviceName: 'Peer Mac',
        ),
        '192.168.1.2',
      );

      expect(emitted, hasLength(1));
      expect(emitted.first.status, TransferStatus.pending);
      expect(emitted.first.isOutgoing, isFalse);
      expect(emitted.first.fileName, 'doc.pdf');
    });

    test('onLanAccepted() uploads file bytes via POST /file/:id', () async {
      final requests = <http.Request>[];
      final client = MockClient((req) async {
        requests.add(req);
        return http.Response('ok', 200);
      });
      final state = await _makeAccountState();
      final svc = FileTransferService(
        registry: LanPeerRegistry(),
        accountState: state,
        identity: DeviceIdentity(id: 'my-dev', name: 'My Mac', platform: 'macos'),
        httpClient: client,
        fileWriter: (_, __) async {},
      );

      const transferId = 'tid-upload';
      svc.setPendingForTest(
        transferId: transferId,
        bytes: Uint8List.fromList([10, 20, 30]),
        lanTarget: _makePeer(ip: '192.168.1.5'),
        transfer: FileTransfer(
          transferId: transferId,
          fileName: 'upload.txt',
          fileSize: 3,
          peerId: 'peer-dev',
          peerName: 'Peer Mac',
          isOutgoing: true,
        ),
      );

      await svc.onLanAccepted(transferId);

      final uploadReq = requests.firstWhere((r) => r.url.path.contains('/file/'));
      expect(uploadReq.url.path, '/file/$transferId');
      expect(uploadReq.bodyBytes, Uint8List.fromList([10, 20, 30]));
    });

    test('reject() emits rejected status', () async {
      final state = await _makeAccountState();
      final svc = FileTransferService(
        registry: LanPeerRegistry(),
        accountState: state,
        identity: DeviceIdentity(id: 'my-dev', name: 'My Mac', platform: 'macos'),
        fileWriter: (_, __) async {},
        httpClient: MockClient((_) async => http.Response('ok', 200)),
      );

      final emitted = <FileTransfer>[];
      svc.transfers.listen(emitted.add);

      await svc.onIncomingRequest(
        FileTransferRequest(
          transferId: 'tid-reject',
          fileName: 'big.zip',
          fileSize: 999,
          fromDeviceId: 'peer-dev',
          fromDeviceName: 'Peer Mac',
        ),
        '192.168.1.2',
      );
      await svc.reject('tid-reject');

      final last = emitted.last;
      expect(last.transferId, 'tid-reject');
      expect(last.status, TransferStatus.rejected);
    });

    test('onRelayChunk() reassembles 4 ordered chunks and writes file', () async {
      String? writtenPath;
      Uint8List? writtenBytes;
      final state = await _makeAccountState();
      final svc = FileTransferService(
        registry: LanPeerRegistry(),
        accountState: state,
        identity: DeviceIdentity(id: 'my-dev', name: 'My Mac', platform: 'macos'),
        fileWriter: (path, bytes) async {
          writtenPath = path;
          writtenBytes = bytes;
        },
      );

      await svc.onRelayRequest(
        FileTransferRequest(
          transferId: 'tid-chunks',
          fileName: 'assembled.bin',
          fileSize: 16,
          fromDeviceId: 'peer-dev',
          fromDeviceName: 'Peer Mac',
        ),
        'peer-dev',
      );

      for (var i = 0; i < 4; i++) {
        final chunkBytes = Uint8List(4)..fillRange(0, 4, i);
        final frame = RelayFrame(
          type: 'file_chunk',
          from: 'peer-dev',
          transferId: 'tid-chunks',
          chunkIndex: i,
          totalChunks: 4,
          data: base64.encode(chunkBytes),
        );
        await svc.onRelayChunk(frame);
      }

      expect(writtenPath, contains('assembled.bin'));
      expect(writtenBytes, isNotNull);
      expect(writtenBytes!.length, 16);
      expect(writtenBytes![0], 0);
      expect(writtenBytes![4], 1);
      expect(writtenBytes![8], 2);
      expect(writtenBytes![12], 3);
    });

    test('onRelayChunk() reassembles 4 out-of-order chunks correctly', () async {
      Uint8List? writtenBytes;
      final state = await _makeAccountState();
      final svc = FileTransferService(
        registry: LanPeerRegistry(),
        accountState: state,
        identity: DeviceIdentity(id: 'my-dev', name: 'My Mac', platform: 'macos'),
        fileWriter: (_, bytes) async { writtenBytes = bytes; },
      );

      await svc.onRelayRequest(
        FileTransferRequest(
          transferId: 'tid-ooo',
          fileName: 'ooo.bin',
          fileSize: 16,
          fromDeviceId: 'peer-dev',
          fromDeviceName: 'Peer Mac',
        ),
        'peer-dev',
      );

      for (final i in [3, 2, 1, 0]) {
        final chunkBytes = Uint8List(4)..fillRange(0, 4, i);
        await svc.onRelayChunk(RelayFrame(
          type: 'file_chunk',
          from: 'peer-dev',
          transferId: 'tid-ooo',
          chunkIndex: i,
          totalChunks: 4,
          data: base64.encode(chunkBytes),
        ));
      }

      expect(writtenBytes, isNotNull);
      expect(writtenBytes!.length, 16);
      expect(writtenBytes![0], 0);
      expect(writtenBytes![4], 1);
      expect(writtenBytes![8], 2);
      expect(writtenBytes![12], 3);
    });
  });
}
