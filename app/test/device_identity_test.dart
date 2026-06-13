import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:clipflow/core/device/device_identity.dart';

void main() {
  group('DeviceIdentity', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('generates a UUID v4 on first load', () async {
      final d = await DeviceIdentity.load();
      expect(d.id, hasLength(36));
      expect(d.id, matches(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      ));
    });

    test('returns same id on repeated loads', () async {
      final d1 = await DeviceIdentity.load();
      final d2 = await DeviceIdentity.load();
      expect(d2.id, equals(d1.id));
    });

    test('name is non-empty', () async {
      final d = await DeviceIdentity.load();
      expect(d.name, isNotEmpty);
    });

    test('toJson includes all required fields with correct httpPort', () {
      const d = DeviceIdentity(id: 'test-uuid', name: 'MyMac', platform: 'macos');
      final j = d.toJson();
      expect(j['deviceId'], 'test-uuid');
      expect(j['name'], 'MyMac');
      expect(j['platform'], 'macos');
      expect(j['httpPort'], 47778);
    });
  });
}
