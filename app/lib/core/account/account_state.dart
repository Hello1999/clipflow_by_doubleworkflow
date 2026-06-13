import 'package:flutter/foundation.dart';
import 'account_service.dart';
import '../settings/settings_service.dart';

enum LoginState { loggedOut, loggingIn, loggedIn, error }

class AccountState extends ChangeNotifier {
  final AccountService _service;
  final SettingsService _settings;
  final String _deviceId;
  final String _deviceName;
  final String _platform;

  LoginState _loginState = LoginState.loggedOut;
  String? _token;
  String? _errorMessage;

  AccountState._({
    required AccountService service,
    required SettingsService settings,
    required String deviceId,
    required String deviceName,
    required String platform,
  })  : _service = service,
        _settings = settings,
        _deviceId = deviceId,
        _deviceName = deviceName,
        _platform = platform;

  static Future<AccountState> load({
    required AccountService service,
    required SettingsService settings,
    required String deviceId,
    required String deviceName,
    required String platform,
  }) async {
    final state = AccountState._(
      service: service,
      settings: settings,
      deviceId: deviceId,
      deviceName: deviceName,
      platform: platform,
    );
    final token = await settings.getToken();
    if (token != null) {
      state._token = token;
      state._loginState = LoginState.loggedIn;
    }
    return state;
  }

  LoginState get loginState => _loginState;
  String? get token => _token;
  String? get errorMessage => _errorMessage;

  Future<void> login(String email, String password) async {
    _loginState = LoginState.loggingIn;
    _errorMessage = null;
    notifyListeners();
    try {
      final resp = await _service.login(email, password);
      await _service.registerDevice(
          resp.token, _deviceId, _deviceName, _platform);
      _token = resp.token;
      await _settings.saveToken(resp.token);
      _loginState = LoginState.loggedIn;
      notifyListeners();
    } catch (e) {
      _loginState = LoginState.error;
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
    }
  }

  Future<void> register(String email, String password) async {
    _loginState = LoginState.loggingIn;
    _errorMessage = null;
    notifyListeners();
    try {
      final resp = await _service.register(email, password);
      await _service.registerDevice(
          resp.token, _deviceId, _deviceName, _platform);
      _token = resp.token;
      await _settings.saveToken(resp.token);
      _loginState = LoginState.loggedIn;
      notifyListeners();
    } catch (e) {
      _loginState = LoginState.error;
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
    }
  }

  Future<void> logout() async {
    _token = null;
    _loginState = LoginState.loggedOut;
    _errorMessage = null;
    await _settings.clearToken();
    notifyListeners();
  }
}
