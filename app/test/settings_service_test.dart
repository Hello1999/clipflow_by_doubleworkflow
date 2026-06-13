import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:clipflow/core/settings/settings_service.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('SettingsService', () {
    test('getServerUrl returns default when not set', () async {
      final svc = SettingsService();
      expect(await svc.getServerUrl(), 'http://localhost:8080');
    });

    test('saveServerUrl + getServerUrl round-trip', () async {
      final svc = SettingsService();
      await svc.saveServerUrl('https://relay.example.com');
      expect(await svc.getServerUrl(), 'https://relay.example.com');
    });

    test('saveServerUrl notifies listeners', () async {
      final svc = SettingsService();
      int calls = 0;
      svc.addListener(() => calls++);
      await svc.saveServerUrl('https://relay.example.com');
      expect(calls, 1);
    });

    test('saveToken / getToken / clearToken round-trip', () async {
      final svc = SettingsService();
      expect(await svc.getToken(), isNull);
      await svc.saveToken('jwt-abc');
      expect(await svc.getToken(), 'jwt-abc');
      await svc.clearToken();
      expect(await svc.getToken(), isNull);
    });
  });
}
