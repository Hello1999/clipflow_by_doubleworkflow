import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsService extends ChangeNotifier {
  static const _keyToken = 'cf_token';
  static const _keyServerUrl = 'cf_server_url';
  static const _defaultServerUrl = 'http://localhost:8080';

  Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyToken);
  }

  Future<void> saveToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyToken, token);
  }

  Future<void> clearToken() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyToken);
  }

  Future<String> getServerUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyServerUrl) ?? _defaultServerUrl;
  }

  Future<void> saveServerUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyServerUrl, url);
    notifyListeners();
  }

  static const _keyExpiresAt = 'cf_expires_at';

  Future<DateTime?> getExpiresAt() async {
    final prefs = await SharedPreferences.getInstance();
    final s = prefs.getString(_keyExpiresAt);
    return s != null ? DateTime.parse(s) : null;
  }

  Future<void> saveExpiresAt(DateTime dt) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyExpiresAt, dt.toIso8601String());
  }

  Future<void> clearExpiresAt() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyExpiresAt);
  }
}
