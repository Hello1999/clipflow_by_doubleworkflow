import 'dart:convert';
import 'package:http/http.dart' as http;
import '../settings/settings_service.dart';

class AuthResponse {
  final String token;
  final DateTime expiresAt;
  AuthResponse({required this.token, required this.expiresAt});
}

class DeviceInfo {
  final String id;
  final String name;
  final String platform;
  final DateTime registeredAt;

  DeviceInfo({
    required this.id,
    required this.name,
    required this.platform,
    required this.registeredAt,
  });

  factory DeviceInfo.fromJson(Map<String, dynamic> map) => DeviceInfo(
        id: map['id'] as String,
        name: map['name'] as String,
        platform: map['platform'] as String,
        registeredAt: DateTime.parse(map['registeredAt'] as String),
      );
}

class AccountService {
  final SettingsService _settings;
  final http.Client _http;

  AccountService({required SettingsService settings, http.Client? httpClient})
      : _settings = settings,
        _http = httpClient ?? http.Client();

  Future<AuthResponse> login(String email, String password) async {
    final base = await _settings.getServerUrl();
    final resp = await _http.post(
      Uri.parse('$base/api/v1/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'password': password}),
    );
    _checkStatus(resp);
    final map = jsonDecode(resp.body) as Map<String, dynamic>;
    return AuthResponse(
      token: map['token'] as String,
      expiresAt: DateTime.parse(map['expiresAt'] as String),
    );
  }

  Future<AuthResponse> register(String email, String password) async {
    final base = await _settings.getServerUrl();
    final resp = await _http.post(
      Uri.parse('$base/api/v1/auth/register'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'password': password}),
    );
    _checkStatus(resp);
    final map = jsonDecode(resp.body) as Map<String, dynamic>;
    return AuthResponse(
      token: map['token'] as String,
      expiresAt: DateTime.parse(map['expiresAt'] as String),
    );
  }

  Future<void> registerDevice(
      String token, String deviceId, String name, String platform) async {
    final base = await _settings.getServerUrl();
    final resp = await _http.post(
      Uri.parse('$base/api/v1/devices'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({'name': name, 'platform': platform, 'publicKey': null}),
    );
    _checkStatus(resp);
  }

  Future<List<DeviceInfo>> listDevices(String token) async {
    final base = await _settings.getServerUrl();
    final resp = await _http.get(
      Uri.parse('$base/api/v1/devices'),
      headers: {'Authorization': 'Bearer $token'},
    );
    _checkStatus(resp);
    final list = jsonDecode(resp.body) as List<dynamic>;
    return list
        .map((e) => DeviceInfo.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> deleteDevice(String token, String deviceId) async {
    final base = await _settings.getServerUrl();
    final resp = await _http.delete(
      Uri.parse('$base/api/v1/devices/$deviceId'),
      headers: {'Authorization': 'Bearer $token'},
    );
    if (resp.statusCode != 204 && resp.statusCode >= 400) {
      _checkStatus(resp);
    }
  }

  void _checkStatus(http.Response resp) {
    if (resp.statusCode >= 400) {
      String msg = resp.body;
      try {
        final map = jsonDecode(resp.body) as Map<String, dynamic>;
        msg = (map['message'] ?? map['error'] ?? resp.body).toString();
      } catch (_) {}
      throw Exception(msg);
    }
  }
}
