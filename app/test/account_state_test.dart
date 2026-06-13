import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:clipflow/core/account/account_state.dart';
import 'package:clipflow/core/account/account_service.dart';
import 'package:clipflow/core/crypto/escrow_service.dart';
import 'package:clipflow/core/settings/settings_service.dart';

const _authJson =
    '{"token":"jwt-tok","expiresAt":"2026-07-01T00:00:00Z"}';

class _FakeSecureStorage implements SecureStorage {
  final _data = <String, String>{};
  @override Future<String?> read({required String key}) async => _data[key];
  @override Future<void> write({required String key, required String value}) async { _data[key] = value; }
  @override Future<void> delete({required String key}) async { _data.remove(key); }
}

AccountService _mockSvc({int loginStatus = 200, int deviceStatus = 200}) {
  return AccountService(
    settings: SettingsService(),
    httpClient: MockClient((req) async {
      if (req.url.path.contains('/auth/')) {
        return http.Response(_authJson, loginStatus,
            headers: {'content-type': 'application/json'});
      }
      return http.Response('{}', deviceStatus,
          headers: {'content-type': 'application/json'});
    }),
  );
}

// EscrowService: GET→404（首次登录无 key），PUT→200（上传 key）
EscrowService _mockEscrow404() => EscrowService(
      settings: SettingsService(),
      httpClient: MockClient((req) async {
        if (req.method == 'GET') return http.Response('', 404);
        return http.Response('{}', 200);
      }),
    );

Future<AccountState> _makeState({
  AccountService? service,
  SettingsService? settings,
  EscrowService? escrow,
  SecureStorage? secureStorage,
}) async {
  return AccountState.load(
    service: service ?? _mockSvc(),
    settings: settings ?? SettingsService(),
    escrow: escrow ?? _mockEscrow404(),
    secureStorage: secureStorage ?? _FakeSecureStorage(),
    deviceId: 'dev-1',
    deviceName: 'Test Mac',
    platform: 'macos',
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('AccountState', () {
    test('initial state is loggedOut when no persisted token', () async {
      final state = await _makeState();
      expect(state.loginState, LoginState.loggedOut);
      expect(state.token, isNull);
    });

    test('load() restores loggedIn when token exists and not expired', () async {
      final future = DateTime.now().add(const Duration(hours: 1));
      SharedPreferences.setMockInitialValues({
        'cf_token': 'saved-tok',
        'cf_expires_at': future.toIso8601String(),
      });
      final state = await _makeState();
      expect(state.loginState, LoginState.loggedIn);
      expect(state.token, 'saved-tok');
    });

    test('load() clears token and sets loggedOut when token is expired', () async {
      final past = DateTime.now().subtract(const Duration(seconds: 1));
      SharedPreferences.setMockInitialValues({
        'cf_token': 'expired-tok',
        'cf_expires_at': past.toIso8601String(),
      });
      final settings = SettingsService();
      final state = await _makeState(settings: settings);
      expect(state.loginState, LoginState.loggedOut);
      expect(state.token, isNull);
      expect(await settings.getToken(), isNull);
      expect(await settings.getExpiresAt(), isNull);
    });

    test('login() success sets loggedIn and groupKey is 32 bytes', () async {
      final settings = SettingsService();
      final state = await _makeState(settings: settings);
      int notifyCount = 0;
      state.addListener(() => notifyCount++);

      await state.login('user@test.com', 'pass1234');

      expect(state.loginState, LoginState.loggedIn);
      expect(state.token, 'jwt-tok');
      expect(state.groupKey, isNotNull);
      expect(state.groupKey, isA<Uint8List>());
      expect(state.groupKey!.length, 32);
      expect(await settings.getToken(), 'jwt-tok');
      expect(await settings.getExpiresAt(), isNotNull);
      expect(notifyCount, greaterThanOrEqualTo(2));
    });

    test('login() failure sets error state', () async {
      final state = await _makeState(service: _mockSvc(loginStatus: 401));
      await state.login('x@x.com', 'wrong');
      expect(state.loginState, LoginState.error);
      expect(state.errorMessage, isNotNull);
      expect(state.token, isNull);
    });

    test('logout() clears token, expiresAt, and groupKey', () async {
      final future = DateTime.now().add(const Duration(hours: 1));
      SharedPreferences.setMockInitialValues({
        'cf_token': 'old-tok',
        'cf_expires_at': future.toIso8601String(),
      });
      final settings = SettingsService();
      final state = await _makeState(settings: settings);
      expect(state.loginState, LoginState.loggedIn);

      await state.logout();

      expect(state.loginState, LoginState.loggedOut);
      expect(state.token, isNull);
      expect(state.groupKey, isNull);
      expect(await settings.getToken(), isNull);
      expect(await settings.getExpiresAt(), isNull);
    });

    test('load() restores groupKey from secure storage on cold start', () async {
      final future = DateTime.now().add(const Duration(hours: 1));
      SharedPreferences.setMockInitialValues({
        'cf_token': 'saved-tok',
        'cf_expires_at': future.toIso8601String(),
      });
      final secure = _FakeSecureStorage();
      final fakeKey = Uint8List(32)..fillRange(0, 32, 0xAB);
      await secure.write(key: 'cf_group_key', value: base64.encode(fakeKey));
      final state = await _makeState(secureStorage: secure);
      expect(state.loginState, LoginState.loggedIn);
      expect(state.groupKey, isNotNull);
      expect(state.groupKey, equals(fakeKey));
    });

    test('login() writes groupKey to secure storage', () async {
      final secure = _FakeSecureStorage();
      final state = await _makeState(secureStorage: secure);
      await state.login('user@test.com', 'pass1234');
      final stored = await secure.read(key: 'cf_group_key');
      expect(stored, isNotNull);
      expect(base64.decode(stored!).length, 32);
    });

    test('logout() deletes groupKey from secure storage', () async {
      final future = DateTime.now().add(const Duration(hours: 1));
      SharedPreferences.setMockInitialValues({
        'cf_token': 'saved-tok',
        'cf_expires_at': future.toIso8601String(),
      });
      final secure = _FakeSecureStorage();
      final fakeKey = Uint8List(32);
      await secure.write(key: 'cf_group_key', value: base64.encode(fakeKey));
      final state = await _makeState(secureStorage: secure);
      await state.logout();
      expect(await secure.read(key: 'cf_group_key'), isNull);
    });
  });
}
