import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:clipflow/core/account/account_service.dart';
import 'package:clipflow/core/settings/settings_service.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('AccountService', () {
    test('login returns AuthResponse on 200', () async {
      final mockClient = MockClient((request) async {
        expect(request.url.path, '/api/v1/auth/login');
        expect(request.method, 'POST');
        return http.Response(
          '{"token":"jwt-xyz","expiresAt":"2026-07-01T00:00:00Z"}',
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final svc = AccountService(
        settings: SettingsService(),
        httpClient: mockClient,
      );
      final resp = await svc.login('user@test.com', 'pass1234');
      expect(resp.token, 'jwt-xyz');
    });

    test('register returns AuthResponse on 200', () async {
      final mockClient = MockClient((request) async {
        expect(request.url.path, '/api/v1/auth/register');
        return http.Response(
          '{"token":"jwt-new","expiresAt":"2026-07-01T00:00:00Z"}',
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final svc = AccountService(
        settings: SettingsService(),
        httpClient: mockClient,
      );
      final resp = await svc.register('new@test.com', 'pass1234');
      expect(resp.token, 'jwt-new');
    });

    test('registerDevice succeeds on 200', () async {
      final mockClient = MockClient((request) async {
        expect(request.url.path, '/api/v1/devices');
        expect(request.headers['Authorization'], 'Bearer tok');
        return http.Response('{}', 200,
            headers: {'content-type': 'application/json'});
      });
      final svc = AccountService(
        settings: SettingsService(),
        httpClient: mockClient,
      );
      await svc.registerDevice('tok', 'dev-id', 'My Mac', 'macos');
      // no exception = success
    });

    test('login throws Exception on 401', () async {
      final mockClient = MockClient((_) async =>
          http.Response('{"message":"invalid credentials"}', 401,
              headers: {'content-type': 'application/json'}));
      final svc = AccountService(
        settings: SettingsService(),
        httpClient: mockClient,
      );
      expect(() => svc.login('x@x.com', 'wrong'), throwsException);
    });

    test('listDevices returns list of DeviceInfo on 200', () async {
      final mockClient = MockClient((_) async => http.Response(
            '[{"id":"d-1","name":"My Mac","platform":"macos","registeredAt":"2026-01-01T00:00:00Z"}]',
            200,
            headers: {'content-type': 'application/json'},
          ));
      final svc =
          AccountService(settings: SettingsService(), httpClient: mockClient);
      final devices = await svc.listDevices('tok');
      expect(devices.length, 1);
      expect(devices.first.id, 'd-1');
      expect(devices.first.name, 'My Mac');
      expect(devices.first.platform, 'macos');
    });

    test('deleteDevice sends DELETE with Authorization header', () async {
      late http.Request captured;
      final mockClient = MockClient((req) async {
        captured = req;
        return http.Response('', 204);
      });
      final svc =
          AccountService(settings: SettingsService(), httpClient: mockClient);
      await svc.deleteDevice('tok', 'd-1');
      expect(captured.method, 'DELETE');
      expect(captured.url.path, '/api/v1/devices/d-1');
      expect(captured.headers['Authorization'], 'Bearer tok');
    });
  });
}
