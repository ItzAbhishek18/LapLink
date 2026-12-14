import 'package:flutter/material.dart';

import '../models/system_stats.dart';
import '../services/laplink_actions.dart';
import '../services/laplink_websocket_service.dart';
import '../services/recent_actions.dart';
import '../theme/app_theme.dart';
import '../wigets/confirm_dialog.dart';
import '../wigets/connection_card.dart';
import 'controls_registry.dart';
import 'pairing_screen.dart';

/// Overview section: connection state, live headline numbers, power quick actions.
/// Every figure comes from the agent; "—" is shown whenever there is no real value.
class OverviewTab extends StatelessWidget {
  const OverviewTab({super.key});

  @override
  Widget build(BuildContext context) {
    final link = LaplinkWebSocketService.instance;
    return SafeArea(
      child: ListenableBuilder(
        listenable: Listenable.merge([link, RecentActions.instance]),
        builder: (context, _) {
          final SystemStats? s = link.isConnected ? link.stats : null;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              _header(),
              const SizedBox(height: 18),
              ConnectionCard(
                link: link,
                onPair: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => const PairingScreen()),
                ),
                onReconnect: link.reconnectNow,
              ),
              const SizedBox(height: 12),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 2.2,
                children: _stats(s),
              ),
              const SizedBox(height: 18),
              _label('QUICK ACTIONS'),
              const SizedBox(height: 10),
              Row(children: [
                for (final a in const [
                  ('lock', Icons.lock_outline_rounded, 'Lock'),
                  ('sleep', Icons.bedtime_outlined, 'Sleep'),
                  ('restart', Icons.restart_alt_rounded, 'Restart'),
                  ('shutdown', Icons.power_settings_new_rounded, 'Shut down'),
                ])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: _QuickButton(
                        icon: a.$2,
                        label: a.$3,
                        danger: a.$1 == 'shutdown' || a.$1 == 'restart',
                        onTap: () {
                          if (!link.isConnected) {
                            showMessage(context, 'Not connected to the laptop yet.');
                          } else {
                            runPowerAction(context, a.$1);
                          }
                        },
                      ),
                    ),
                  ),
              ]),
              if (RecentActions.instance.ids.isNotEmpty) ...[
                const SizedBox(height: 18),
                _label('RECENTLY USED'),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final id in RecentActions.instance.ids)
                    if (controlById(id) != null)
                      ActionChip(
                        avatar: Icon(controlById(id)!.icon, size: 18, color: AppTheme.primary),
                        label: Text(controlById(id)!.title),
                        backgroundColor: AppTheme.surface,
                        side: const BorderSide(color: AppTheme.border),
                        onPressed: () => openControl(context, controlById(id)!),
                      ),
                ]),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _header() => Row(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.asset(
            'assets/images/laplink_logo.png',
            width: 44,
            height: 44,
            errorBuilder: (_, __, ___) => const Icon(Icons.devices_rounded, color: AppTheme.primary, size: 36),
          ),
        ),
        const SizedBox(width: 12),
        const Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('LAPLINK', style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold, letterSpacing: 2)),
            Text('ONE APP. COMPLETE LAPTOP CONTROL',
                style: TextStyle(color: AppTheme.secondary, fontSize: 10, letterSpacing: 1.2)),
          ]),
        ),
      ]);

  Widget _label(String t) => Text(t,
      style: const TextStyle(
          fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 1.5, color: AppTheme.secondary));

  List<Widget> _stats(SystemStats? s) {
    // Primary system drive: prefer C:, else the first reported disk.
    DiskInfo? disk;
    if (s != null && s.disks.isNotEmpty) {
      disk = s.disks.first;
      for (final d in s.disks) {
        if (d.mount.toUpperCase().startsWith('C')) {
          disk = d;
          break;
        }
      }
    }
    final GpuInfo? gpu = s?.gpu;
    String network = '—';
    String? networkSub;
    if (s != null) {
      if (s.ssid != null) {
        network = 'Wi-Fi';
        networkSub = s.ssid;
      } else if (s.ip != null) {
        network = 'Connected';
        networkSub = s.ip;
      } else {
        network = 'No network';
      }
    }
    return [
      _Stat(Icons.battery_charging_full_rounded, 'Battery',
          s != null && s.batteryPercent != null ? '${s.batteryPercent}%' : '—',
          s == null ? null : (s.batteryPercent == null ? 'No battery' : (s.charging == true ? 'Charging' : 'On battery'))),
      _Stat(Icons.memory_rounded, 'CPU', s != null ? '${s.cpuPercent.round()}%' : '—', null),
      _Stat(Icons.videogame_asset_outlined, 'GPU',
          gpu?.percent != null ? '${gpu!.percent!.round()}%' : '—',
          s == null ? null : (gpu == null ? 'Unavailable' : gpu.name)),
      _Stat(Icons.sd_storage_rounded, 'RAM', s != null ? '${s.memPercent.round()}%' : '—',
          s != null ? '${formatBytes(s.memAvailable)} free' : null),
      _Stat(Icons.storage_rounded, 'Storage', disk != null ? '${disk.percent.round()}%' : '—',
          disk != null ? '${formatBytes(disk.free)} free on ${disk.mount.replaceAll('\\', '')}' : null),
      _Stat(Icons.wifi_rounded, 'Network', network, networkSub),
      _Stat(Icons.swap_vert_rounded, 'Transfer',
          s != null ? '↓ ${formatBytes(s.downBytesPerSec)}/s' : '—',
          s != null ? '↑ ${formatBytes(s.upBytesPerSec)}/s' : null),
      _Stat(Icons.schedule_rounded, 'Uptime', s != null ? formatUptime(s.uptimeSeconds) : '—', null),
    ];
  }
}

class _Stat extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String? sub;
  const _Stat(this.icon, this.label, this.value, this.sub);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(children: [
        Icon(icon, color: AppTheme.primary, size: 22),
        const SizedBox(width: 10),
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(color: AppTheme.secondary, fontSize: 11)),
            Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
            if (sub != null)
              Text(sub!, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppTheme.secondary, fontSize: 10)),
          ]),
        ),
      ]),
    );
  }
}

class _QuickButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool danger;
  final VoidCallback onTap;
  const _QuickButton({required this.icon, required this.label, required this.onTap, this.danger = false});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: AppTheme.border)),
          child: Column(children: [
            Icon(icon, color: danger ? AppTheme.danger : Colors.white70),
            const SizedBox(height: 4),
            Text(label, style: const TextStyle(fontSize: 10), maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
      ),
    );
  }
}
