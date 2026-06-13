import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:clipflow/core/account/account_state.dart';
import 'package:clipflow/core/account/account_service.dart';
import 'package:clipflow/core/settings/settings_service.dart';

const _authJson =
    '{"token":"jwt-tok","expiresAt":"2026-07-01T00:00:00Z"}';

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

Future<AccountState> _makeState({
  AccountService? service,
  SettingsService? settings,
}) async {
  return AccountState.load(
    service: service ?? _mockSvc(),
    settings: settings ?? SettingsService(),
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

    test('load() restores loggedIn state from persisted token', () async {
      SharedPreferences.setMockInitialValues({'cf_token': 'saved-tok'});
      final state = await _makeState();
      expect(state.loginState, LoginState.loggedIn);
      expect(state.token, 'saved-tok');
    });

    test('login() success transitions to loggedIn and saves token', () async {
      final settings = SettingsService();
      final state = await _makeState(settings: settings);
      int notifyCount = 0;
      state.addListener(() => notifyCount++);

      await state.login('user@test.com', 'pass1234');

      expect(state.loginState, LoginState.loggedIn);
      expect(state.token, 'jwt-tok');
      expect(await settings.getToken(), 'jwt-tok');
      expect(notifyCount, greaterThanOrEqualTo(2)); // loggingIn + loggedIn
    });

    test('login() failure sets error state', () async {
      final state = await _makeState(service: _mockSvc(loginStatus: 401));
      await state.login('x@x.com', 'wrong');
      expect(state.loginState, LoginState.error);
      expect(state.errorMessage, isNotNull);
      expect(state.token, isNull);
    });

    test('logout() clears token and transitions to loggedOut', () async {
      SharedPreferences.setMockInitialValues({'cf_token': 'old-tok'});
      final settings = SettingsService();
      final state = await _makeState(settings: settings);
      expect(state.loginState, LoginState.loggedIn);

      await state.logout();

      expect(state.loginState, LoginState.loggedOut);
      expect(state.token, isNull);
      expect(await settings.getToken(), isNull);
    });
  });
}
