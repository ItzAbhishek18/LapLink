import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/models/entities.dart';
import '../../core/models/system_stats.dart';
import '../../core/networking/connection_service.dart';
import '../../core/networking/protocol.dart';
import '../../core/utils/format.dart';
import '../../shared/themes/app_theme.dart';
import '../../shared/widgets/common.dart';

class MonitorScreen extends StatefulWidget {
  final bool active; // polling of the process list only happens while visible
  const MonitorScreen({super.key, this.active = true});
  @override
  State<MonitorScreen> createState() => _MonitorScreenState();
}

class _MonitorScreenState extends State<MonitorScreen> {
  final link = ConnectionService.instance;
  Timer? _t;
  bool _busy = false;
  String _sort = 'cpu';
  List<ProcessInfo> _procs = const [];
  String? _err;

  @override
  void initState() {
    super.initState();
    link.addListener(_sync);
    _sync();
  }

  @override
  void didUpdateWidget(covariant MonitorScreen o) {
    super.didUpdateWidget(o);
    _sync();
  }

  @override
  void dispose() {
    link.removeListener(_sync);
    _t?.cancel();
    super.dispose();
  }

  void _sync() {
    final want = widget.active && link.isConnected;
    if (want && _t == null) {
      _poll();
      _t = Timer.periodic(const Duration(seconds: 3), (_) => _poll());
    } else if (!want && _t != null) {
      _t!.cancel();
      _t = null;
    }
  }

  Future<void> _poll() async {
    if (_busy || !link.isConnected) return;
    _busy = true;
    try {
      final r = await link.call('system', 'processes', {
        'sort': _sort,
        'limit': 8,
      });
      if (mounted)
        setState(() {
          _procs = ((r['processes'] as List?) ?? const [])
              .map(
                (e) => ProcessInfo.fromJson((e as Map).cast<String, dynamic>()),
              )
              .toList();
          _err = null;
        });
    } on LaplinkException catch (e) {
      if (mounted) setState(() => _err = e.message);
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Monitoring')),
    body: ListenableBuilder(
      listenable: link,
      builder: (context, _) {
        final s = link.stats;
        if (s == null)
          return NeedsConnection(
            child: const Center(
              child: Text(
                'Waiting for data…',
                style: TextStyle(color: AppTheme.secondary),
              ),
            ),
          );
        final h = link.history;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            if (!link.isConnected)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                  'Connection lost – showing last known values',
                  style: TextStyle(color: AppTheme.warning),
                ),
              ),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionLabel('Processor'),
                  Text(
                    s.cpuName,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.secondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  UsageBar(
                    s.cpuPercent / 100,
                    label: '${s.cpuPercent.round()}%',
                  ),
                  const SizedBox(height: 8),
                  Sparkline(values: h.cpu, maxY: 100),
                  const SizedBox(height: 6),
                  KV(
                    'Cores / threads',
                    '${s.coresPhysical ?? '?'} / ${s.coresLogical ?? '?'}',
                  ),
                  if (s.cpuFreqMhz != null)
                    KV(
                      'Clock',
                      '${(s.cpuFreqMhz! / 1000).toStringAsFixed(2)} GHz',
                    ),
                  KV(
                    'Temperature',
                    s.cpuTemperatureC != null
                        ? '${s.cpuTemperatureC!.round()} °C'
                        : 'not exposed by Windows sensors',
                  ),
                ],
              ),
            ),
            _gpu(s, h.gpu),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionLabel('Memory'),
                  UsageBar(
                    s.memory.percent / 100,
                    label: '${s.memory.percent.round()}%',
                  ),
                  const SizedBox(height: 8),
                  Sparkline(values: h.memory, maxY: 100),
                  const SizedBox(height: 6),
                  KV(
                    'Used / total',
                    '${formatBytes(s.memory.used)} / ${formatBytes(s.memory.total)}',
                  ),
                ],
              ),
            ),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionLabel('Battery'),
                  if (s.battery == null)
                    const Text('No battery detected')
                  else ...[
                    Text(
                      '${s.battery!.percent}%  ·  ${s.battery!.charging ? 'Charging' : 'On battery'}',
                      style: const TextStyle(fontSize: 16),
                    ),
                    const SizedBox(height: 8),
                    UsageBar(s.battery!.percent / 100, invert: true),
                    if (s.battery!.secondsLeft != null)
                      KV(
                        'Estimated time left',
                        formatUptime(s.battery!.secondsLeft!),
                      ),
                  ],
                ],
              ),
            ),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionLabel('Storage'),
                  for (final d in s.disks) ...[
                    Text(
                      '${d.mount}   ${formatBytes(d.free)} free of ${formatBytes(d.total)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 4),
                    UsageBar(d.percent / 100, label: '${d.percent.round()}%'),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionLabel('Network'),
                  KV('IP address', s.network.ip ?? 'unavailable'),
                  KV(
                    'Connection',
                    s.network.connection == 'wifi'
                        ? 'Wi-Fi ${s.network.ssid ?? ''}'
                        : (s.network.connection == 'other'
                              ? 'Wired / other'
                              : 'None'),
                  ),
                  KV('Download', '${formatBytes(s.network.downBytesPerSec)}/s'),
                  Sparkline(
                    values: h.netDown,
                    color: AppTheme.success,
                    height: 36,
                  ),
                  KV('Upload', '${formatBytes(s.network.upBytesPerSec)}/s'),
                  Sparkline(
                    values: h.netUp,
                    color: AppTheme.warning,
                    height: 36,
                  ),
                  KV(
                    'Phone ↔ laptop latency',
                    link.latencyMs != null
                        ? '${link.latencyMs} ms'
                        : 'measuring…',
                  ),
                ],
              ),
            ),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionLabel('Top processes'),
                  Row(
                    children: [
                      for (final o in const [
                        ('cpu', 'CPU'),
                        ('memory', 'Memory'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(o.$2),
                            selected: _sort == o.$1,
                            onSelected: (_) {
                              setState(() => _sort = o.$1);
                              _poll();
                            },
                          ),
                        ),
                    ],
                  ),
                  if (_err != null)
                    Text(
                      _err!,
                      style: const TextStyle(
                        color: AppTheme.danger,
                        fontSize: 12,
                      ),
                    ),
                  for (final p in _procs)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              p.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                          SizedBox(
                            width: 56,
                            child: Text(
                              '${p.cpuPercent.toStringAsFixed(1)}%',
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.secondary,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 76,
                            child: Text(
                              p.memoryBytes == null
                                  ? '—'
                                  : formatBytes(p.memoryBytes!),
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.secondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionLabel('System'),
                  KV('Host', s.hostname),
                  KV('OS', s.os),
                  KV('Uptime', formatUptime(s.uptimeSeconds)),
                  KV('Graphs cover', '${h.length} samples this session'),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );

  Widget _gpu(SystemStats s, List<double> hist) {
    final g = s.gpu;
    if (g == null) {
      return const AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionLabel('Graphics'),
            Text('GPU load unavailable'),
            SizedBox(height: 4),
            Text(
              'Live GPU figures need an NVIDIA driver (nvidia-smi) on the laptop. Windows does not expose them for other GPUs here.',
              style: TextStyle(fontSize: 12, color: AppTheme.secondary),
            ),
          ],
        ),
      );
    }
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLabel('Graphics'),
          Text(
            g.name,
            style: const TextStyle(fontSize: 12, color: AppTheme.secondary),
          ),
          const SizedBox(height: 8),
          if (g.percent != null) ...[
            UsageBar(g.percent! / 100, label: '${g.percent!.round()}%'),
            const SizedBox(height: 8),
            Sparkline(values: hist, maxY: 100),
          ] else
            const Text(
              'Load not reported by the driver',
              style: TextStyle(fontSize: 12, color: AppTheme.secondary),
            ),
          if (g.temperatureC != null)
            KV('Temperature', '${g.temperatureC!.round()} °C'),
          if (g.memUsedMb != null && g.memTotalMb != null)
            KV(
              'VRAM',
              '${(g.memUsedMb! / 1024).toStringAsFixed(1)} / ${(g.memTotalMb! / 1024).toStringAsFixed(1)} GB',
            ),
        ],
      ),
    );
  }
}
