const int kLanDiscoveryPort = 47777;
const int kLanHttpPort = 47778;

class LanPeer {
  final String deviceId;
  final String name;
  final String platform;
  final String ip;
  final int httpPort;
  final DateTime lastSeen;

  const LanPeer({
    required this.deviceId,
    required this.name,
    required this.platform,
    required this.ip,
    required this.httpPort,
    required this.lastSeen,
  });

  LanPeer refresh() => LanPeer(
    deviceId: deviceId,
    name: name,
    platform: platform,
    ip: ip,
    httpPort: httpPort,
    lastSeen: DateTime.now(),
  );

  bool get isOnline => DateTime.now().difference(lastSeen).inSeconds < 10;

  Uri get clipUri => Uri.parse('http://$ip:$httpPort/clip');
}
