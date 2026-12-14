/// A phone that is paired with the laptop (`devices.list`). Tokens never leave the laptop.
class TrustedDevice {
  final String id;
  final String name;
  final DateTime created;
  final DateTime lastSeen;
  final bool online;
  final bool isCurrent;
  const TrustedDevice(
    this.id,
    this.name,
    this.created,
    this.lastSeen,
    this.online,
    this.isCurrent,
  );

  factory TrustedDevice.fromJson(Map<String, dynamic> j) => TrustedDevice(
    j['id'] as String,
    (j['name'] ?? 'Unnamed device') as String,
    _fromEpoch(j['created']),
    _fromEpoch(j['last_seen']),
    j['online'] == true,
    j['current'] == true,
  );

  static List<TrustedDevice> listFromPayload(Map<String, dynamic> payload) =>
      ((payload['devices'] as List?) ?? const [])
          .map(
            (e) => TrustedDevice.fromJson((e as Map).cast<String, dynamic>()),
          )
          .toList();
}

/// One security-relevant event recorded on the laptop (`audit.recent`).
class AuditEvent {
  final DateTime time;
  final String event;
  final bool ok;
  final String? device;
  final String? ip;
  const AuditEvent(this.time, this.event, this.ok, this.device, this.ip);

  factory AuditEvent.fromJson(Map<String, dynamic> j) => AuditEvent(
    _fromEpoch(j['ts']),
    (j['event'] ?? '') as String,
    j['ok'] != false,
    j['device'] as String?,
    j['ip'] as String?,
  );

  static List<AuditEvent> listFromPayload(Map<String, dynamic> payload) =>
      ((payload['events'] as List?) ?? const [])
          .map((e) => AuditEvent.fromJson((e as Map).cast<String, dynamic>()))
          .toList();

  /// Plain-language description for the history list.
  String get description {
    const labels = {
      'pair.ok': 'Phone paired',
      'pair.refused': 'Pairing attempt refused',
      'ws.auth_failed': 'Connection rejected (bad credentials)',
      'device.unpair': 'Phone unpaired itself',
      'device.revoke': 'Phone access revoked',
      'device.rename': 'Phone renamed',
      'pin.issued': 'New pairing PIN issued',
      'power.lock': 'Laptop locked',
      'power.sleep': 'Sleep requested',
      'power.shutdown': 'Shutdown requested',
      'power.restart': 'Restart requested',
      'power.cancel': 'Shutdown/restart cancelled',
      'file.download': 'File downloaded',
      'file.upload': 'File uploaded',
      'file.rename': 'File renamed',
      'file.delete': 'File deleted',
      'file.mkdir': 'Folder created',
    };
    return labels[event] ?? event;
  }
}

DateTime _fromEpoch(Object? v) =>
    DateTime.fromMillisecondsSinceEpoch((((v as num?) ?? 0) * 1000).round());

/// "just now", "5 min ago", "3 h ago", "2 d ago".
String formatAgo(DateTime t, {DateTime? now}) {
  final d = (now ?? DateTime.now()).difference(t);
  if (d.inMinutes < 1) return 'just now';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  if (d.inDays < 1) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}
