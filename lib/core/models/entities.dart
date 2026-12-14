DateTime _t(Object? v) =>
    DateTime.fromMillisecondsSinceEpoch((((v as num?) ?? 0) * 1000).round());

class ProcessInfo {
  final int pid;
  final String name;
  final double cpuPercent;
  final int? memoryBytes;
  const ProcessInfo(this.pid, this.name, this.cpuPercent, this.memoryBytes);
  factory ProcessInfo.fromJson(Map<String, dynamic> j) => ProcessInfo(
    (j['pid'] as num).toInt(),
    (j['name'] ?? '?') as String,
    (j['cpu_percent'] as num?)?.toDouble() ?? 0,
    (j['memory_bytes'] as num?)?.toInt(),
  );
}

class TrustedDevice {
  final String id, name;
  final DateTime created, lastSeen;
  final bool online, isCurrent;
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
    (j['name'] ?? 'Device') as String,
    _t(j['created']),
    _t(j['last_seen']),
    j['online'] == true,
    j['current'] == true,
  );
}

class AuditEvent {
  final DateTime time;
  final String event;
  final bool ok;
  final String? device, ip;
  const AuditEvent(this.time, this.event, this.ok, this.device, this.ip);
  factory AuditEvent.fromJson(Map<String, dynamic> j) => AuditEvent(
    _t(j['ts']),
    (j['event'] ?? '') as String,
    j['ok'] != false,
    j['device'] as String?,
    j['ip'] as String?,
  );

  String get description =>
      const {
        'pair.ok': 'Phone paired',
        'pair.refused': 'Pairing attempt refused',
        'ws.auth_failed': 'Connection rejected (bad credentials)',
        'device.unpair': 'Phone unpaired itself',
        'devices.revoke': 'Phone access revoked',
        'device.revoke': 'Phone access revoked',
        'devices.rename': 'Phone renamed',
        'pin.issued': 'New pairing PIN issued',
        'power.lock': 'Laptop locked',
        'power.sleep': 'Sleep requested',
        'power.shutdown': 'Shutdown requested',
        'power.restart': 'Restart requested',
        'power.schedule_shutdown': 'Shutdown scheduled',
        'power.cancel': 'Shutdown/restart cancelled',
        'file.download': 'File downloaded',
        'file.upload': 'File uploaded',
        'files.rename': 'File renamed',
        'files.delete': 'File deleted',
        'files.mkdir': 'Folder created',
        'apps.launch': 'Application launched',
        'apps.add_shortcut': 'Shortcut added',
        'automation.run': 'Automation run',
        'automation.save': 'Automation saved',
        'clipboard.settings': 'Clipboard sync setting changed',
      }[event] ??
      event;
}

class FileEntry {
  final String name, ext;
  final bool isDir, writable;
  final int size;
  final DateTime? modified;
  const FileEntry(
    this.name,
    this.isDir,
    this.size,
    this.modified,
    this.ext,
    this.writable,
  );
  factory FileEntry.fromJson(Map<String, dynamic> j) => FileEntry(
    (j['name'] ?? '') as String,
    j['is_dir'] == true,
    (j['size'] as num?)?.toInt() ?? 0,
    j['modified'] == null ? null : _t(j['modified']),
    (j['ext'] ?? '') as String,
    j['writable'] == true,
  );
}

class SearchHit {
  final String path, name;
  final bool isDir;
  final int size;
  const SearchHit(this.path, this.name, this.isDir, this.size);
  factory SearchHit.fromJson(Map<String, dynamic> j) => SearchHit(
    (j['path'] ?? '') as String,
    (j['name'] ?? '') as String,
    j['is_dir'] == true,
    (j['size'] as num?)?.toInt() ?? 0,
  );
}

class AppEntry {
  final String id, name, category, kind;
  final bool favorite;
  const AppEntry(this.id, this.name, this.category, this.kind, this.favorite);
  factory AppEntry.fromJson(Map<String, dynamic> j) => AppEntry(
    j['id'] as String,
    (j['name'] ?? '') as String,
    (j['category'] ?? 'Apps') as String,
    (j['kind'] ?? 'app') as String,
    j['favorite'] == true,
  );
}

class NowPlaying {
  final bool available, playing;
  final String? title, artist, app;
  const NowPlaying(
    this.available,
    this.playing,
    this.title,
    this.artist,
    this.app,
  );
  factory NowPlaying.fromJson(Map<String, dynamic> j) => NowPlaying(
    j['available'] == true,
    j['playing'] == true,
    j['title'] as String?,
    j['artist'] as String?,
    j['app'] as String?,
  );
}

class ClipItem {
  final DateTime time;
  final String source, text;
  const ClipItem(this.time, this.source, this.text);
  factory ClipItem.fromJson(Map<String, dynamic> j) => ClipItem(
    _t(j['ts']),
    (j['source'] ?? '') as String,
    (j['text'] ?? '') as String,
  );
}

class NotificationItem {
  final String id, kind, level, title, body;
  final DateTime time;
  const NotificationItem(
    this.id,
    this.kind,
    this.level,
    this.title,
    this.body,
    this.time,
  );
  factory NotificationItem.fromJson(Map<String, dynamic> j) => NotificationItem(
    (j['id'] ?? '') as String,
    (j['kind'] ?? 'system') as String,
    (j['level'] ?? 'info') as String,
    (j['title'] ?? '') as String,
    (j['body'] ?? '') as String,
    _t(j['ts']),
  );
}

class AutoStep {
  final String module, action;
  final Map<String, dynamic> payload;
  const AutoStep(this.module, this.action, [this.payload = const {}]);
  factory AutoStep.fromJson(Map<String, dynamic> j) => AutoStep(
    (j['module'] ?? '') as String,
    (j['action'] ?? '') as String,
    j['payload'] is Map
        ? (j['payload'] as Map).cast<String, dynamic>()
        : const {},
  );
  Map<String, dynamic> toJson() => {
    'module': module,
    'action': action,
    'payload': payload,
  };

  String get label {
    switch ('$module.$action') {
      case 'apps.launch':
        return 'Launch ${payload['name'] ?? 'application'}';
      case 'media.play_pause':
        return 'Play / pause';
      case 'media.mute':
        return 'Mute / unmute';
      case 'media.volume_up':
        return 'Volume up';
      case 'media.volume_down':
        return 'Volume down';
      case 'keyboard.press':
        return 'Press ${[...((payload['modifiers'] as List?) ?? const []), payload['key']].join('+')}';
      case 'power.lock':
        return 'Lock laptop';
      case 'automation.wait':
        return 'Wait ${payload['ms']} ms';
      default:
        return '$module.$action';
    }
  }
}

class AutoProfile {
  final String id, name, icon;
  final List<AutoStep> steps;
  const AutoProfile(this.id, this.name, this.icon, this.steps);
  factory AutoProfile.fromJson(Map<String, dynamic> j) => AutoProfile(
    j['id'] as String,
    (j['name'] ?? '') as String,
    (j['icon'] ?? 'bolt') as String,
    ((j['steps'] as List?) ?? const [])
        .map((e) => AutoStep.fromJson((e as Map).cast<String, dynamic>()))
        .toList(),
  );
}
