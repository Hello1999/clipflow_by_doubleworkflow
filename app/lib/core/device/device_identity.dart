import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

class DeviceIdentity {
  final String id;
  final String name;
  final String platform;

  const DeviceIdentity({
    required this.id,
    required this.name,
    required this.platform,
  });

  static Future<DeviceIdentity> load() async {
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString('cf_device_id');
    if (id == null) {
      id = const Uuid().v4();
      await prefs.setString('cf_device_id', id);
    }
    return DeviceIdentity(
      id: id,
      name: Platform.localHostname,
      platform: Platform.operatingSystem,
    );
  }

  Map<String, dynamic> toJson() => {
    'deviceId': id,
    'name': name,
    'platform': platform,
    'httpPort': 47778,
  };
}
