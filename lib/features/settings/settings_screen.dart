import 'package:flutter/material.dart';

import '../../core/networking/connection_service.dart';
import '../../core/services/device_registry.dart';
import '../../core/services/prefs.dart';
import '../../core/utils/format.dart';
import '../../shared/themes/app_theme.dart';
import '../../shared/widgets/common.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final l = ConnectionService.instance;
    final prefs = Prefs.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListenableBuilder(
        listenable: Listenable.merge([l, prefs]),
        builder: (context, _) {
          final p = l.profile;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              const SectionLabel('Touchpad'),
              AppCard(
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Text('Pointer speed'),
                        Expanded(
                          child: Slider(
                            value: prefs.sensitivity,
                            min: .5,
                            max: 4,
                            onChanged: (v) => prefs.update(sens: v),
                          ),
                        ),
                      ],
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Tap to click'),
                      value: prefs.tapToClick,
                      onChanged: (v) => prefs.update(tap: v),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Natural scrolling'),
                      subtitle: const Text(
                        'Content follows your fingers',
                        style: TextStyle(fontSize: 11),
                      ),
                      value: prefs.naturalScroll,
                      onChanged: (v) => prefs.update(natural: v),
                    ),
                  ],
                ),
              ),
              const SectionLabel('Keyboard'),
              AppCard(
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Live typing'),
                  subtitle: const Text(
                    'Send each letter as you type instead of using Send',
                    style: TextStyle(fontSize: 11),
                  ),
                  value: prefs.liveTyping,
                  onChanged: (v) => prefs.update(live: v),
                ),
              ),
              const SectionLabel('Connection & diagnostics'),
              AppCard(
                child: Column(
                  children: [
                    KV('State', l.state.name),
                    KV('Laptop', l.laptopName ?? '—'),
                    KV('Signed in as', l.authorizedAs ?? '—'),
                    KV('Agent version', l.agentVersion ?? '—'),
                    KV(
                      'Encryption',
                      p == null
                          ? '—'
                          : (p.tls
                                ? 'TLS, certificate pinned'
                                : 'NONE (plain network)'),
                    ),
                    KV(
                      'Certificate',
                      p != null && p.fingerprint.isNotEmpty
                          ? shortFingerprint(p.fingerprint)
                          : '—',
                    ),
                    KV(
                      'Latency',
                      l.latencyMs != null ? '${l.latencyMs} ms' : '—',
                    ),
                    KV('Reconnects this session', '${l.reconnectCount}'),
                    KV(
                      'Connected for',
                      l.connectedSince == null
                          ? '—'
                          : formatUptime(
                              DateTime.now()
                                  .difference(l.connectedSince!)
                                  .inSeconds,
                            ),
                    ),
                    KV('Data received', formatBytes(l.bytesReceived)),
                    KV('Last close code', l.lastCloseCode?.toString() ?? '—'),
                    if (l.lastError != null)
                      KV(
                        'Last error',
                        l.lastError!.length > 60
                            ? '${l.lastError!.substring(0, 60)}…'
                            : l.lastError!,
                      ),
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: l.profile == null ? null : l.reconnectNow,
                        child: const Text('Reconnect now'),
                      ),
                    ),
                  ],
                ),
              ),
              if (l.logLines.isNotEmpty)
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Connection log',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      for (final s in l.logLines.reversed.take(12))
                        Text(
                          s,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.secondary,
                            fontFamily: 'monospace',
                          ),
                        ),
                    ],
                  ),
                ),
              const SectionLabel('Security'),
              AppCard(
                child: const Text(
                  'Access tokens are kept in the Android Keystore-backed secure store and are never written to logs. The connection is encrypted (TLS) and pinned to the certificate you confirmed when pairing. Do not forward port 8765 to the internet: LAPLINK 2.0 is designed for your own network, or for a VPN you control.',
                  style: TextStyle(fontSize: 12, color: AppTheme.secondary),
                ),
              ),
              if (p != null)
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.danger,
                  ),
                  onPressed: () async {
                    if (await confirmAction(
                      context,
                      title: 'Unpair "${p.label}"?',
                      message: 'This phone loses access to that laptop until you pair again.',
                      confirmLabel: 'Unpair',
                    )) {
                      await DeviceRegistry.instance.remove(p.agentId);
                    }
                  },
                  child: const Text('Unpair this laptop'),
                ),
              const SectionLabel('About'),
              const AppCard(
                child: Column(
                  children: [KV('LAPLINK app', '2.0.0'), KV('Protocol', '2')],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
