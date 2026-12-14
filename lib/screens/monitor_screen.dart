import 'dart:async';

import 'package:flutter/material.dart';

import '../models/process_info.dart';
import '../models/system_stats.dart';
import '../services/laplink_websocket_service.dart';
import '../theme/app_theme.dart';
import '../wigets/sparkline.dart';

/// Monitoring section. Values are real measurements from the laptop; anything the
/// hardware/driver does not expose is shown as unavailable instead of a made-up number.
class MonitorScreen extends StatefulWidget {
  /// True while this screen is visible. The process list is only polled then.
  final bool active;
  const MonitorScreen({super.key, this.active = true});

  @override
  State<MonitorScreen> createState() => _MonitorScreenState();
}

class _MonitorScreenState extends State<MonitorScreen> {
  final link = LaplinkWebSocketService.instance;
  Timer? _timer;
  bool _polling = false;
  String _sort = 'cpu';
  List<ProcessInfo> _procs = const [];
  String? _procError;

  @override
  void initState() {
    super.initState();
    link.addListener(_sync);
    _sync();
  }

  @override
  void didUpdateWidget(covariant MonitorScreen old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    link.removeListener(_sync);
    _timer?.cancel();
    super.dispose();
  }

  /// Poll only while visible and connected (no background polling).
  void _sync() {
    final bool want = widget.active && link.isConnected;
    if (want && _timer == null) {
      _poll();
      _timer = Timer.periodic(const Duration(seconds: 3), (_) => _poll());
    } else if (!want && _timer != null) {
      _timer!.cancel();
      _timer = null;
    }
  }

  Future<void> _poll() async {
    if (_polling || !link.isConnected) return;
    _polling = true;
    try {
      final r = await link.request('monitor.processes', {'sort': _sort, 'limit': 8});
      if (mounted) {
        setState(() {
          _procs = ProcessInfo.listFromPayload(r);
          _procError = null;
        });
      }
    } on LaplinkException catch (e) {
      if (mounted) setState(() => _procError = e.message);
    } finally {
      _polling = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Monitoring')),
      body: ListenableBuilder(
        listenable: link,
        builder: (context, _) {
          final s = link.stats;
          if (s == null) {
            return Center(
              child: Text(link.isConnected ? 'Waiting for data…' : 'Not connected',
                  style: const TextStyle(color: AppTheme.secondary)),
            );
          }
          final h = link.history;
          return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
            if (!link.isConnected)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text('Connection lost – showing last known values', style: TextStyle(color: AppTheme.warning)),
              ),
            _Card('Processor', [
              Text(s.cpuName, style: const TextStyle(fontSize: 12, color: AppTheme.secondary)),
              const SizedBox(height: 8),
              _Bar(s.cpuPercent / 100, '${s.cpuPercent.toStringAsFixed(0)}%'),
              const SizedBox(height: 8),
              Sparkline(values: h.cpu, maxY: 100),
              const SizedBox(height: 6),
              Text(
                '${s.coresPhysical ?? '?'} cores / ${s.coresLogical ?? '?'} threads'
                '${s.cpuFreqMhz != null ? '  ·  ${(s.cpuFreqMhz! / 1000).toStringAsFixed(2)} GHz' : ''}',
                style: const TextStyle(fontSize: 12, color: AppTheme.secondary),
              ),
              const SizedBox(height: 6),
              Text(
                s.temperatureC != null
                    ? 'Temperature ${s.temperatureC!.toStringAsFixed(0)} °C'
                    : 'Temperature: not exposed by Windows sensors',
                style: const TextStyle(fontSize: 12, color: AppTheme.secondary),
              ),
            ]),
            _gpuCard(s, h.gpu),
            _Card('Memory', [
              _Bar(s.memPercent / 100, '${s.memPercent.toStringAsFixed(0)}%'),
              const SizedBox(height: 8),
              Sparkline(values: h.memory, maxY: 100),
              const SizedBox(height: 6),
              Text('${formatBytes(s.memUsed)} used of ${formatBytes(s.memTotal)}  ·  ${formatBytes(s.memAvailable)} available',
                  style: const TextStyle(fontSize: 12, color: AppTheme.secondary)),
            ]),
            _Card('Battery', [
              Text(
                s.batteryPercent == null
                    ? 'No battery detected'
                    : '${s.batteryPercent}%  ·  ${s.charging == true ? 'Charging' : 'On battery'}',
                style: const TextStyle(fontSize: 16),
              ),
              if (s.batteryPercent != null) ...[const SizedBox(height: 8), _Bar(s.batteryPercent! / 100, '', invert: true)],
            ]),
            _Card('Disks', [
              if (s.disks.isEmpty) const Text('No disks reported', style: TextStyle(color: AppTheme.secondary)),
              for (final d in s.disks) ...[
                Text('${d.mount}   ${formatBytes(d.free)} free of ${formatBytes(d.total)}', style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 4),
                _Bar(d.percent / 100, '${d.percent.toStringAsFixed(0)}%'),
                const SizedBox(height: 10),
              ],
            ]),
            _Card('Network', [
              _Row('IP address', s.ip ?? 'unavailable'),
              _Row('Wi-Fi', s.ssid ?? 'not on Wi-Fi / unavailable'),
              _Row('Download', '${formatBytes(s.downBytesPerSec)}/s'),
              const SizedBox(height: 4),
              Sparkline(values: h.netDown, color: AppTheme.success, height: 36),
              const SizedBox(height: 6),
              _Row('Upload', '${formatBytes(s.upBytesPerSec)}/s'),
              const SizedBox(height: 4),
              Sparkline(values: h.netUp, color: AppTheme.warning, height: 36),
              const SizedBox(height: 6),
              _Row('Link latency', link.latencyMs != null ? '${link.latencyMs} ms' : 'measuring…'),
            ]),
            _processCard(),
            _Card('System', [
              _Row('Host', s.hostname),
              _Row('OS', s.os.split(' (').first),
              _Row('Uptime', formatUptime(s.uptimeSeconds)),
              _Row('Graphs cover', '${h.length} samples this session'),
            ]),
          ]);
        },
      ),
    );
  }

  Widget _gpuCard(SystemStats s, List<double> history) {
    final g = s.gpu;
    if (g == null) {
      return const _Card('Graphics', [
        Text('GPU load unavailable', style: TextStyle(fontSize: 14)),
        SizedBox(height: 4),
        Text(
          'Live GPU figures need an NVIDIA driver (nvidia-smi) on the laptop. '
          'Windows does not expose them for other GPUs here.',
          style: TextStyle(fontSize: 12, color: AppTheme.secondary),
        ),
      ]);
    }
    return _Card('Graphics', [
      Text(g.name, style: const TextStyle(fontSize: 12, color: AppTheme.secondary)),
      const SizedBox(height: 8),
      if (g.percent != null) ...[
        _Bar(g.percent! / 100, '${g.percent!.toStringAsFixed(0)}%'),
        const SizedBox(height: 8),
        Sparkline(values: history, maxY: 100),
      ] else
        const Text('Load: not reported by the driver', style: TextStyle(fontSize: 12, color: AppTheme.secondary)),
      const SizedBox(height: 6),
      Text(
        [
          if (g.temperatureC != null) 'Temperature ${g.temperatureC!.toStringAsFixed(0)} °C',
          if (g.memUsedMb != null && g.memTotalMb != null)
            'VRAM ${(g.memUsedMb! / 1024).toStringAsFixed(1)} / ${(g.memTotalMb! / 1024).toStringAsFixed(1)} GB',
        ].join('  ·  '),
        style: const TextStyle(fontSize: 12, color: AppTheme.secondary),
      ),
    ]);
  }

  Widget _processCard() {
    return _Card('Top processes', [
      Row(children: [
        for (final o in const [('cpu', 'CPU'), ('memory', 'Memory')])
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
      ]),
      const SizedBox(height: 8),
      if (_procError != null) Text(_procError!, style: const TextStyle(color: AppTheme.danger, fontSize: 12)),
      if (_procs.isEmpty && _procError == null)
        const Text('Loading…', style: TextStyle(color: AppTheme.secondary, fontSize: 12)),
      for (final p in _procs)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Expanded(child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13))),
            SizedBox(
              width: 56,
              child: Text('${p.cpuPercent.toStringAsFixed(1)}%', textAlign: TextAlign.right,
                  style: const TextStyle(fontSize: 12, color: AppTheme.secondary)),
            ),
            SizedBox(
              width: 76,
              child: Text(p.memoryBytes == null ? '—' : formatBytes(p.memoryBytes!), textAlign: TextAlign.right,
                  style: const TextStyle(fontSize: 12, color: AppTheme.secondary)),
            ),
          ]),
        ),
    ]);
  }
}

class _Card extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _Card(this.title, this.children);
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppTheme.border),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title.toUpperCase(),
              style: const TextStyle(fontSize: 11, letterSpacing: 1.4, fontWeight: FontWeight.bold, color: AppTheme.secondary)),
          const SizedBox(height: 10),
          ...children,
        ]),
      );
}

/// Usage bar: green normally, amber above 75 %, red above 90 %.
/// With [invert] (battery) low values are the bad ones.
class _Bar extends StatelessWidget {
  final double value;
  final String label;
  final bool invert;
  const _Bar(this.value, this.label, {this.invert = false});

  Color get _color {
    final double v = invert ? 1 - value : value;
    if (v > 0.9) return AppTheme.danger;
    if (v > 0.75) return AppTheme.warning;
    return AppTheme.success;
  }

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: value.clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: AppTheme.border,
              color: _color,
            ),
          ),
        ),
        if (label.isNotEmpty) ...[const SizedBox(width: 10), Text(label)],
      ]);
}

class _Row extends StatelessWidget {
  final String k;
  final String v;
  const _Row(this.k, this.v);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Text(k, style: const TextStyle(color: AppTheme.secondary, fontSize: 12)),
          const Spacer(),
          Flexible(child: Text(v, textAlign: TextAlign.right, style: const TextStyle(fontSize: 13))),
        ]),
      );
}
