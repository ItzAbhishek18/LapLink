import 'dart:convert';

/// One paired laptop. The token is stored only in secure storage (see ProfileStore).
class DeviceProfile {
  final String agentId; // stable id of the laptop agent
  String name; // laptop host name
  String label; // user-chosen display name
  final String host;
  final int port;
  final bool tls;
  final String
  fingerprint; // pinned certificate SHA-256 (hex), empty for plain connections
  final String token;
  final String deviceId; // this phone's id on that laptop
  List<String> macs;

  DeviceProfile({
    required this.agentId,
    required this.name,
    required this.host,
    required this.port,
    required this.tls,
    required this.fingerprint,
    required this.token,
    required this.deviceId,
    String? label,
    this.macs = const [],
  }) : label = label ?? name;

  Uri http(String path, [Map<String, String>? q]) => Uri(
    scheme: tls ? 'https' : 'http',
    host: host,
    port: port,
    path: path,
    queryParameters: q,
  );
  Uri get ws =>
      Uri(scheme: tls ? 'wss' : 'ws', host: host, port: port, path: '/ws');

  DeviceProfile withHost(String newHost) => DeviceProfile(
    agentId: agentId,
    name: name,
    host: newHost,
    port: port,
    tls: tls,
    fingerprint: fingerprint,
    token: token,
    deviceId: deviceId,
    label: label,
    macs: macs,
  );

  Map<String, dynamic> toJson() => {
    'agentId': agentId,
    'name': name,
    'label': label,
    'host': host,
    'port': port,
    'tls': tls,
    'fingerprint': fingerprint,
    'token': token,
    'deviceId': deviceId,
    'macs': macs,
  };

  factory DeviceProfile.fromJson(Map<String, dynamic> j) => DeviceProfile(
    agentId: (j['agentId'] ?? '') as String,
    name: (j['name'] ?? 'Laptop') as String,
    label: j['label'] as String?,
    host: j['host'] as String,
    port: (j['port'] as num).toInt(),
    tls: j['tls'] == true,
    fingerprint: (j['fingerprint'] ?? '') as String,
    token: j['token'] as String,
    deviceId: (j['deviceId'] ?? '') as String,
    macs: ((j['macs'] as List?) ?? const []).cast<String>(),
  );

  static List<DeviceProfile> decodeList(String s) => (jsonDecode(s) as List)
      .map((e) => DeviceProfile.fromJson((e as Map).cast<String, dynamic>()))
      .toList();
  static String encodeList(List<DeviceProfile> l) =>
      jsonEncode(l.map((e) => e.toJson()).toList());
}
