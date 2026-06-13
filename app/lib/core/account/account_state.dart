import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'account_service.dart';
import '../crypto/crypto_service.dart';
import '../crypto/escrow_service.dart';
import '../settings/settings_service.dart';

abstract class SecureStorage {
  Future<String?> read({required String key});
  Future<void> write({required String key, required String value});
  Future<void> delete({required String key});
}

class FlutterSecureStorageAdapter implements SecureStorage {
  final _s = const FlutterSecureStorage();
  @override Future<String?> read({required String key}) => _s.read(key: key);
  @override Future<void> write({required String key, required String value}) =>
      _s.write(key: key, value: value);
  @override Future<void> delete({required String key}) => _s.delete(key: key);
}

enum LoginState { loggedOut, loggingIn, loggedIn, error }

class AccountState extends ChangeNotifier {
  final AccountService _service;
  final SettingsService _settings;
  final EscrowService _escrow;
  final SecureStorage _secureStorage;
  final String _deviceId;
  final String _deviceName;
  final String _platform;

  LoginState _loginState = LoginState.loggedOut;
  String? _token;
  String? _errorMessage;
  Uint8List? groupKey;

  AccountState._({
    required AccountService service,
    required SettingsService settings,
    required EscrowService escrow,
    required SecureStorage secureStorage,
    required String deviceId,
    required String deviceName,
    required String platform,
  })  : _service = service,
        _settings = settings,
        _escrow = escrow,
        _secureStorage = secureStorage,
        _deviceId = deviceId,
        _deviceName = deviceName,
        _platform = platform;

  static Future<AccountState> load({
    required AccountService service,
    required SettingsService settings,
    required EscrowService escrow,
    required SecureStorage secureStorage,
    required String deviceId,
    required String deviceName,
    required String platform,
  }) async {
    final state = AccountState._(
      service: service,
      settings: settings,
      escrow: escrow,
      secureStorage: secureStorage,
      deviceId: deviceId,
      deviceName: deviceName,
      platform: platform,
    );
    final token = await settings.getToken();
    final expiresAt = await settings.getExpiresAt();
    if (token != null &&
        expiresAt != null &&
        expiresAt.isAfter(DateTime.now())) {
      state._token = token;
      state._loginState = LoginState.loggedIn;
      final stored = await secureStorage.read(key: 'cf_group_key');
      if (stored != null) {
        state.groupKey = base64.decode(stored);
      }
    } else if (token != null) {
      await settings.clearToken();
      await settings.clearExpiresAt();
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
      await _postAuthSetup(resp, password);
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
      await _postAuthSetup(resp, password);
      _loginState = LoginState.loggedIn;
      notifyListeners();
    } catch (e) {
      _loginState = LoginState.error;
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
    }
  }

  Future<void> _postAuthSetup(AuthResponse resp, String password) async {
    _token = resp.token;
    await _settings.saveToken(resp.token);
    await _settings.saveExpiresAt(resp.expiresAt);
    final key = await _escrow.fetchGroupKey(resp.token, password);
    if (key != null) {
      groupKey = key;
    } else {
      groupKey = CryptoService.randomBytes(32);
      await _escrow.pushGroupKey(resp.token, groupKey!, password);
    }
    await _secureStorage.write(
      key: 'cf_group_key',
      value: base64.encode(groupKey!),
    );
  }

  Future<void> logout() async {
    _token = null;
    groupKey = null;
    _loginState = LoginState.loggedOut;
    _errorMessage = null;
    await _settings.clearToken();
    await _settings.clearExpiresAt();
    await _secureStorage.delete(key: 'cf_group_key');
    notifyListeners();
  }
}
