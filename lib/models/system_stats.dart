/// Live Windows measurements pushed by the agent (`system.stats` event / `system.info`).
/// Every optional field is null when Windows could not provide it - the UI must show
/// an "unavailable" state, never a placeholder number.
class DiskInfo {
  final String mount;
  final int total;
  final int used;
  final int free;
  final double percent;
  const DiskInfo(this.mount, this.total, this.used, this.free, this.percent);

  factory DiskInfo.fromJson(Map<String, dynamic> j) => DiskInfo(
    j['mount'] as String,
    (j['total'] as num).toInt(),
    (j['used'] as num).toInt(),
    (j['free'] as num).toInt(),
    (j['percent'] as num).toDouble(),
  );
}

/// GPU reading. Only present when the laptop exposes one (currently NVIDIA via
/// `nvidia-smi`); every individual field may still be null when the driver reports N/A.
class GpuInfo {
  final String name;
  final double? percent;
  final double? temperatureC;
  final double? memUsedMb;
  final double? memTotalMb;
  const GpuInfo(
    this.name, {
    this.percent,
    this.temperatureC,
    this.memUsedMb,
    this.memTotalMb,
  });

  factory GpuInfo.fromJson(Map<String, dynamic> j) => GpuInfo(
    (j['name'] ?? 'GPU') as String,
    percent: (j['percent'] as num?)?.toDouble(),
    temperatureC: (j['temperature_c'] as num?)?.toDouble(),
    memUsedMb: (j['memory_used_mb'] as num?)?.toDouble(),
    memTotalMb: (j['memory_total_mb'] as num?)?.toDouble(),
  );
}

class SystemStats {
  final String hostname;
  final String os;
  final String cpuName;
  final int? coresPhysical;
  final int? coresLogical;
  final double cpuPercent;
  final int? cpuFreqMhz;
  final int memTotal;
  final int memUsed;
  final int memAvailable;
  final double memPercent;
  final int? batteryPercent;
  final bool? charging;
  final List<DiskInfo> disks;
  final String? ip;
  final String? ssid;
  final int upBytesPerSec;
  final int downBytesPerSec;
  final int uptimeSeconds;
  final double? temperatureC;
  final GpuInfo? gpu;

  const SystemStats({
    required this.hostname,
    required this.os,
    required this.cpuName,
    this.coresPhysical,
    this.coresLogical,
    required this.cpuPercent,
    this.cpuFreqMhz,
    required this.memTotal,
    required this.memUsed,
    required this.memAvailable,
    required this.memPercent,
    this.batteryPercent,
    this.charging,
    required this.disks,
    this.ip,
    this.ssid,
    required this.upBytesPerSec,
    required this.downBytesPerSec,
    required this.uptimeSeconds,
    this.temperatureC,
    this.gpu,
  });

  factory SystemStats.fromJson(Map<String, dynamic> j) {
    final mem = j['memory'] as Map<String, dynamic>;
    final net = (j['network'] as Map<String, dynamic>?) ?? const {};
    final bat = j['battery'] as Map<String, dynamic>?;
    return SystemStats(
      hostname: (j['hostname'] ?? '') as String,
      os: (j['os'] ?? '') as String,
      cpuName: (j['cpu_name'] ?? 'Unknown CPU') as String,
      coresPhysical: (j['cores_physical'] as num?)?.toInt(),
      coresLogical: (j['cores_logical'] as num?)?.toInt(),
      cpuPercent: (j['cpu_percent'] as num).toDouble(),
      cpuFreqMhz: (j['cpu_freq_mhz'] as num?)?.toInt(),
      memTotal: (mem['total'] as num).toInt(),
      memUsed: (mem['used'] as num).toInt(),
      memAvailable: (mem['available'] as num).toInt(),
      memPercent: (mem['percent'] as num).toDouble(),
      batteryPercent: (bat?['percent'] as num?)?.toInt(),
      charging: bat?['charging'] as bool?,
      disks: ((j['disks'] as List?) ?? const [])
          .map((e) => DiskInfo.fromJson(e as Map<String, dynamic>))
          .toList(),
      ip: net['ip'] as String?,
      ssid: net['ssid'] as String?,
      upBytesPerSec: (net['up_bytes_per_s'] as num?)?.toInt() ?? 0,
      downBytesPerSec: (net['down_bytes_per_s'] as num?)?.toInt() ?? 0,
      uptimeSeconds: (j['uptime_seconds'] as num).toInt(),
      temperatureC: (j['temperature_c'] as num?)?.toDouble(),
      gpu: j['gpu'] is Map
          ? GpuInfo.fromJson((j['gpu'] as Map).cast<String, dynamic>())
          : null,
    );
  }
}

String formatBytes(num bytes) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  double v = bytes.toDouble();
  int i = 0;
  while (v >= 1024 && i < units.length - 1) {
    v /= 1024;
    i++;
  }
  return '${v.toStringAsFixed(i == 0 ? 0 : 1)} ${units[i]}';
}

String formatUptime(int seconds) {
  final d = seconds ~/ 86400;
  final h = (seconds % 86400) ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  if (d > 0) return '${d}d ${h}h';
  if (h > 0) return '${h}h ${m}m';
  return '${m}m';
}
