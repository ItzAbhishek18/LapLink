/// One row of the laptop's process list (`monitor.processes`). Command lines are never sent.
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

  static List<ProcessInfo> listFromPayload(Map<String, dynamic> payload) =>
      ((payload['processes'] as List?) ?? const [])
          .map((e) => ProcessInfo.fromJson((e as Map).cast<String, dynamic>()))
          .toList();
}
