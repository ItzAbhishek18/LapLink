class MemInfo {
  final int total, used, available;
  final double percent;
  const MemInfo(this.total, this.used, this.available, this.percent);
}

class DiskInfo {
  final String mount;
  final int total, used, free;
  final double percent;
  const DiskInfo(this.mount, this.total, this.used, this.free, this.percent);
}

class GpuInfo {
  final String name;
  final double? percent, temperatureC, memUsedMb, memTotalMb;
  const GpuInfo(
    this.name, {
    this.percent,
    this.temperatureC,
    this.memUsedMb,
    this.memTotalMb,
  });
}

class BatteryInfo {
  final int percent;
  final bool charging;
  final int? secondsLeft;
  const BatteryInfo(this.percent, this.charging, this.secondsLeft);
}

class NetInfo {
  final String? ip, ssid;
  final String connection; // wifi | other | none
  final int upBytesPerSec, downBytesPerSec;
  const NetInfo(
    this.ip,
    this.ssid,
    this.connection,
    this.upBytesPerSec,
    this.downBytesPerSec,
  );
}

/// A snapshot measured on the laptop. Optional fields are null when the hardware/driver does not expose them.
class SystemStats {
  final String hostname, os, cpuName;
  final int? coresPhysical, coresLogical, cpuFreqMhz;
  final double cpuPercent;
  final double? cpuTemperatureC;
  final MemInfo memory;
  final List<DiskInfo> disks;
  final GpuInfo? gpu;
  final BatteryInfo? battery;
  final NetInfo network;
  final int uptimeSeconds;
  final List<String> macs;

  const SystemStats({
    required this.hostname,
    required this.os,
    required this.cpuName,
    required this.cpuPercent,
    required this.memory,
    required this.disks,
    required this.network,
    required this.uptimeSeconds,
    this.coresPhysical,
    this.coresLogical,
    this.cpuFreqMhz,
    this.cpuTemperatureC,
    this.gpu,
    this.battery,
    this.macs = const [],
  });

  factory SystemStats.fromJson(Map<String, dynamic> j) {
    final m = (j['memory'] as Map).cast<String, dynamic>();
    final n = ((j['network'] ?? const {}) as Map).cast<String, dynamic>();
    final g = j['gpu'] is Map
        ? (j['gpu'] as Map).cast<String, dynamic>()
        : null;
    final b = j['battery'] is Map
        ? (j['battery'] as Map).cast<String, dynamic>()
        : null;
    return SystemStats(
      hostname: (j['hostname'] ?? 'Laptop') as String,
      os: (j['os'] ?? '') as String,
      cpuName: (j['cpu_name'] ?? 'CPU') as String,
      cpuPercent: (j['cpu_percent'] as num?)?.toDouble() ?? 0,
      coresPhysical: (j['cores_physical'] as num?)?.toInt(),
      coresLogical: (j['cores_logical'] as num?)?.toInt(),
      cpuFreqMhz: (j['cpu_freq_mhz'] as num?)?.toInt(),
      cpuTemperatureC: (j['cpu_temperature_c'] as num?)?.toDouble(),
      memory: MemInfo(
        (m['total'] as num).toInt(),
        (m['used'] as num).toInt(),
        (m['available'] as num).toInt(),
        (m['percent'] as num).toDouble(),
      ),
      disks: ((j['disks'] as List?) ?? const []).map((e) {
        final d = (e as Map).cast<String, dynamic>();
        return DiskInfo(
          (d['mount'] ?? '?') as String,
          (d['total'] as num).toInt(),
          (d['used'] as num).toInt(),
          (d['free'] as num).toInt(),
          (d['percent'] as num).toDouble(),
        );
      }).toList(),
      gpu: g == null
          ? null
          : GpuInfo(
              (g['name'] ?? 'GPU') as String,
              percent: (g['percent'] as num?)?.toDouble(),
              temperatureC: (g['temperature_c'] as num?)?.toDouble(),
              memUsedMb: (g['memory_used_mb'] as num?)?.toDouble(),
              memTotalMb: (g['memory_total_mb'] as num?)?.toDouble(),
            ),
      battery: b == null
          ? null
          : BatteryInfo(
              (b['percent'] as num).toInt(),
              b['charging'] == true,
              (b['seconds_left'] as num?)?.toInt(),
            ),
      network: NetInfo(
        n['ip'] as String?,
        n['ssid'] as String?,
        (n['connection'] ?? 'none') as String,
        (n['up_bytes_per_s'] as num?)?.toInt() ?? 0,
        (n['down_bytes_per_s'] as num?)?.toInt() ?? 0,
      ),
      uptimeSeconds: (j['uptime_seconds'] as num?)?.toInt() ?? 0,
      macs: ((j['macs'] as List?) ?? const [])
          .map((e) => ((e as Map)['mac'] ?? '') as String)
          .where((s) => s.isNotEmpty)
          .toList(),
    );
  }
}
