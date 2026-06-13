import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../settings/settings_service.dart';
import 'crypto_service.dart';

class EscrowService {
  final SettingsService _settings;
  final http.Client _http;

  EscrowService({required SettingsService settings, http.Client? httpClient})
      : _settings = settings,
        _http = httpClient ?? http.Client();

  Future<Uint8List?> fetchGroupKey(String token, String password) async {
    final base = await _settings.getServerUrl();
    final resp = await _http.get(
      Uri.parse('$base/api/v1/escrow/group-key'),
      headers: {'Authorization': 'Bearer $token'},
    );
    if (resp.statusCode == 404) return null;
    if (resp.statusCode >= 400) {
      throw Exception('escrow fetch failed: ${resp.statusCode}');
    }
    final map = jsonDecode(resp.body) as Map<String, dynamic>;
    final salt = base64.decode(map['salt'] as String);
    final ciphertext = base64.decode(map['ciphertext'] as String);
    final kek = await CryptoService.deriveKey(password, salt);
    return CryptoService.decrypt(ciphertext, kek);
  }

  Future<void> pushGroupKey(
      String token, Uint8List groupKey, String password) async {
    final salt = CryptoService.randomBytes(16);
    final kek = await CryptoService.deriveKey(password, salt);
    final ciphertext = await CryptoService.encrypt(groupKey, kek);
    final base = await _settings.getServerUrl();
    final resp = await _http.put(
      Uri.parse('$base/api/v1/escrow/group-key'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({
        'ciphertext': base64.encode(ciphertext),
        'salt': base64.encode(salt),
      }),
    );
    if (resp.statusCode >= 400) {
      throw Exception('escrow push failed: ${resp.statusCode}');
    }
  }
}
