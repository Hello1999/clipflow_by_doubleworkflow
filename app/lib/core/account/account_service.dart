import 'dart:convert';
import 'package:http/http.dart' as http;
import '../settings/settings_service.dart';

class AuthResponse {
  final String token;
  final DateTime expiresAt;
  AuthResponse({required this.token, required this.expiresAt});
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
