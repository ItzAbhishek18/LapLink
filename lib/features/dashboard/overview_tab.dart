import 'package:flutter/material.dart';

import '../../core/models/system_stats.dart';
import '../../core/networking/connection_service.dart';
import '../../core/services/device_registry.dart';
import '../../core/services/prefs.dart';
import '../../core/utils/format.dart';
import '../../shared/themes/app_theme.dart';
import '../../shared/widgets/common.dart';
import '../pairing/pairing_screen.dart';
import 'registry.dart';

const _tileIds = {
  'battery': 'Battery',
  'cpu': 'CPU',
  'gpu': 'GPU',
  'ram': 'Memory',
  'storage': 'Storage',
  'network': 'Network',
  'transfer': 'Transfer',
  'uptime': 'Uptime',
};

/// Overview: connection, live headline numbers (customisable), power quick actions, recently used controls.
/// Every number comes from the laptop; "—" means there is no real value to show.
class OverviewTab extends StatelessWidget {
  const OverviewTab({super.key});
  @override
  Widget build(BuildContext context) {
    final link = ConnectionService.instance;
    return SafeArea(
      child: ListenableBuilder(
        listenable: Listenable.merge([
          link,
          Prefs.instance,
          recentControls,
          DeviceRegistry.instance,
        ]),
        builder: (context, _) {
          final s = link.isConnected ? link.stats : null;
          final tiles = _tiles(s)
              .where((t) => !Prefs.instance.hiddenTiles.contains(t.id))
              .toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.asset(
                      'assets/images/laplink_logo.png',
                      width: 44,
                      height: 44,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.devices_rounded,
                        color: AppTheme.primary,
                        size: 36,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'LAPLINK',
                          style: TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 2,
                          ),
                        ),
                        Text(
                          'ONE APP. COMPLETE LAPTOP CONTROL',
                          style: TextStyle(
                            color: AppTheme.secondary,
                            fontSize: 10,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Customise',
                    icon: const Icon(Icons.tune_rounded),
                    onPressed: () => _customise(context),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _ConnectionCard(link),
              const SizedBox(height: 4),
              if (tiles.isNotEmpty)
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 2.2,
                  children: tiles,
                ),
              const SectionLabel('Quick actions'),
              Row(
                children: [
                  for (final a in const [
                    ('lock', Icons.lock_outline_rounded, 'Lock'),
                    ('sleep', Icons.bedtime_outlined, 'Sleep'),
                    ('restart', Icons.restart_alt_rounded, 'Restart'),
                    ('shutdown', Icons.power_settings_new_rounded, 'Shut down'),
                  ])
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: _Quick(
                          a.$2,
                          a.$3,
                          a.$1 == 'shutdown' || a.$1 == 'restart',
                          () => _power(context, a.$1),
                        ),
                      ),
                    ),
                ],
              ),
              if (recentControls.value.isNotEmpty) ...[
                const SectionLabel('Recently used'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final id in recentControls.value)
                      if (controlById(id) != null)
                        ActionChip(
                          avatar: Icon(
                            controlById(id)!.icon,
                            size: 18,
                            color: AppTheme.primary,
                          ),
                          label: Text(controlById(id)!.title),
                          backgroundColor: AppTheme.surface,
                          side: const BorderSide(color: AppTheme.border),
                          onPressed: () =>
                              openControl(context, controlById(id)!),
                        ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Future<void> _power(BuildContext c, String a) async {
    if (!ConnectionService.instance.isConnected)
      return showMsg(c, 'Not connected to the laptop yet.');
    if (a != 'lock') {
      final ok = await confirmAction(
        c,
        title: {
          'sleep': 'Put the laptop to sleep?',
          'restart': 'Restart the laptop?',
          'shutdown': 'Shut down the laptop?',
        }[a]!,
        message: a == 'sleep' ? 'The connection will drop until it wakes.' : 'Unsaved work on the laptop may be lost. It restarts/shuts down in 10 seconds; you can cancel from Controls > Power.',
        confirmLabel: 'Yes, do it',
      );
      if (!ok || !c.mounted) return;
    }
    await run(
      c,
      'power',
      a,
      a == 'lock' ? {} : {'confirm': true},
      a == 'lock' ? 'Laptop locked' : 'Command sent',
    );
  }

  void _customise(BuildContext c) => showModalBottomSheet<void>(
    context: c,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Overview widgets',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              for (final e in _tileIds.entries)
                CheckboxListTile(
                  dense: true,
                  value: !Prefs.instance.hiddenTiles.contains(e.key),
                  title: Text(e.value),
                  onChanged: (v) {
                    final h = {...Prefs.instance.hiddenTiles};
                    v == true ? h.remove(e.key) : h.add(e.key);
                    Prefs.instance.update(hidden: h);
                    set(() {});
                  },
                ),
            ],
          ),
        ),
      ),
    ),
  );

  List<_Stat> _tiles(SystemStats? s) {
    DiskInfo? d;
    if (s != null && s.disks.isNotEmpty) {
      d = s.disks.first;
      for (final x in s.disks) {
        if (x.mount.toUpperCase().startsWith('C')) {
          d = x;
          break;
        }
      }
    }
    final b = s?.battery, g = s?.gpu;
    final n = s?.network;
    return [
      _Stat(
        'battery',
        Icons.battery_charging_full_rounded,
        'Battery',
        b != null ? '${b.percent}%' : '—',
        s == null
            ? null
            : (b == null
                  ? 'No battery'
                  : (b.charging ? 'Charging' : 'On battery')),
      ),
      _Stat(
        'cpu',
        Icons.memory_rounded,
        'CPU',
        s != null ? '${s.cpuPercent.round()}%' : '—',
        null,
      ),
      _Stat(
        'gpu',
        Icons.videogame_asset_outlined,
        'GPU',
        g?.percent != null ? '${g!.percent!.round()}%' : '—',
        s == null ? null : (g == null ? 'Unavailable' : g.name),
      ),
      _Stat(
        'ram',
        Icons.sd_storage_rounded,
        'Memory',
        s != null ? '${s.memory.percent.round()}%' : '—',
        s != null ? '${formatBytes(s.memory.available)} free' : null,
      ),
      _Stat(
        'storage',
        Icons.storage_rounded,
        'Storage',
        d != null ? '${d.percent.round()}%' : '—',
        d != null ? '${formatBytes(d.free)} free' : null,
      ),
      _Stat(
        'network',
        Icons.wifi_rounded,
        'Network',
        n == null
            ? '—'
            : (n.connection == 'wifi'
                  ? 'Wi-Fi'
                  : (n.connection == 'other' ? 'Connected' : 'No network')),
        n?.ssid ?? n?.ip,
      ),
      _Stat(
        'transfer',
        Icons.swap_vert_rounded,
        'Transfer',
        n != null ? '↓ ${formatBytes(n.downBytesPerSec)}/s' : '—',
        n != null ? '↑ ${formatBytes(n.upBytesPerSec)}/s' : null,
      ),
      _Stat(
        'uptime',
        Icons.schedule_rounded,
        'Uptime',
        s != null ? formatUptime(s.uptimeSeconds) : '—',
        null,
      ),
    ];
  }
}

class _ConnectionCard extends StatelessWidget {
  final ConnectionService l;
  const _ConnectionCard(this.l);
  @override
  Widget build(BuildContext context) {
    final p = l.profile;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.laptop_rounded, color: AppTheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  p?.label ?? 'No laptop paired',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              StatusPill(l.state),
            ],
          ),
          if (p != null) ...[
            const SizedBox(height: 8),
            Text(
              [
                '${p.host}:${p.port}',
                p.tls ? 'encrypted (pinned)' : 'NOT encrypted',
                if (l.isConnected && l.latencyMs != null) '${l.latencyMs} ms',
                if (l.agentVersion != null) 'agent ${l.agentVersion}',
              ].join('  ·  '),
              style: TextStyle(
                color: p.tls ? AppTheme.secondary : AppTheme.warning,
                fontSize: 12,
              ),
            ),
            if (l.state == LinkState.reconnecting)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: LinearProgressIndicator(minHeight: 2),
              ),
            if (!l.isConnected && l.state != LinkState.authFailed)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: OutlinedButton(
                  onPressed: l.reconnectNow,
                  child: const Text('Reconnect now'),
                ),
              ),
            if (l.state == LinkState.authFailed)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: FilledButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const PairingScreen(),
                    ),
                  ),
                  child: const Text('Pair again'),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String id, label, value;
  final IconData icon;
  final String? sub;
  const _Stat(this.id, this.icon, this.label, this.value, this.sub);
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppTheme.border),
    ),
    child: Row(
      children: [
        Icon(icon, color: AppTheme.primary, size: 22),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(color: AppTheme.secondary, fontSize: 11),
              ),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (sub != null)
                Text(
                  sub!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppTheme.secondary,
                    fontSize: 10,
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Quick extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool danger;
  final VoidCallback onTap;
  const _Quick(this.icon, this.label, this.danger, this.onTap);
  @override
  Widget build(BuildContext context) => Material(
    color: AppTheme.surface,
    borderRadius: BorderRadius.circular(14),
    child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.border),
        ),
        child: Column(
          children: [
            Icon(icon, color: danger ? AppTheme.danger : Colors.white70),
            const SizedBox(height: 4),
            Text(label, style: const TextStyle(fontSize: 10), maxLines: 1),
          ],
        ),
      ),
    ),
  );
}
