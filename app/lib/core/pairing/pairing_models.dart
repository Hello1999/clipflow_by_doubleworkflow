class PairRequest {
  final String deviceId;
  final String name;
  final String platform;
  final String ip;
  final int httpPort;
  final String pubkeyBase64;

  const PairRequest({
    required this.deviceId,
    required this.name,
    required this.platform,
    required this.ip,
    required this.httpPort,
    required this.pubkeyBase64,
  });

  factory PairRequest.fromJson(Map<String, dynamic> j, String senderIp) {
    return PairRequest(
      deviceId: j['deviceId'] as String,
      name: j['name'] as String,
      platform: j['platform'] as String,
      ip: j['ip'] as String? ?? senderIp,
      httpPort: (j['httpPort'] as int?) ?? 47778,
      pubkeyBase64: j['pubkeyBase64'] as String,
    );
  }

  Map<String, dynamic> toJson() => {
    'deviceId': deviceId,
    'name': name,
    'platform': platform,
    'ip': ip,
    'httpPort': httpPort,
    'pubkeyBase64': pubkeyBase64,
  };
}

class PairedDevice {
  final String deviceId;
  final String name;
  final String platform;
  final DateTime pairedAt;

  const PairedDevice({
    required this.deviceId,
    required this.name,
    required this.platform,
    required this.pairedAt,
  });

  factory PairedDevice.fromJson(Map<String, dynamic> j) => PairedDevice(
    deviceId: j['deviceId'] as String,
    name: j['name'] as String,
    platform: j['platform'] as String,
    pairedAt: DateTime.parse(j['pairedAt'] as String),
  );

  Map<String, dynamic> toJson() => {
    'deviceId': deviceId,
    'name': name,
    'platform': platform,
    'pairedAt': pairedAt.toIso8601String(),
  };
}
