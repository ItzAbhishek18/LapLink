import 'package:flutter/material.dart';

import '../services/laplink_websocket_service.dart';
import '../theme/app_theme.dart';

/// Live connection status card. Everything shown comes from the connection service.
class ConnectionCard extends StatelessWidget {
  final LaplinkWebSocketService link;
  final VoidCallback onPair;
  final VoidCallback onReconnect;

  const ConnectionCard({
    super.key,
    required this.link,
    required this.onPair,
    required this.onReconnect,
  });

  (String, Color) _badge() {
    switch (link.state) {
      case LinkState.connected:
        return ('ONLINE', AppTheme.success);
      case LinkState.connecting:
      case LinkState.reconnecting:
        return ('CONNECTING', AppTheme.warning);
      case LinkState.unpaired:
        return ('NOT PAIRED', Colors.grey);
      case LinkState.authFailed:
        return ('UNAUTHORISED', AppTheme.danger);
      case LinkState.disconnected:
        return ('OFFLINE', AppTheme.warning);
    }
  }

  String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'just now';
    if (d.inHours < 1) return '${d.inMinutes} min ago';
    if (d.inDays < 1) return '${d.inHours} h ago';
    return '${d.inDays} d ago';
  }

  @override
  Widget build(BuildContext context) {
    final (label, color) = _badge();
    final s = link.stats;
    final bool paired = link.state != LinkState.unpaired;
    final List<String> lines = [
      if (link.authorizedDevice != null) 'Paired as ${link.authorizedDevice}',
      if (s?.ip != null) 'IP ${s!.ip}${s.ssid != null ? '  ·  ${s.ssid}' : ''}',
      if (link.latencyMs != null && link.isConnected)
        'Latency ${link.latencyMs} ms',
      if (!link.isConnected && link.lastConnected != null)
        'Last connected ${_ago(link.lastConnected!)}',
    ];

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.laptop_windows_rounded,
                color: AppTheme.primary,
                size: 32,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      link.laptopName ?? 'Windows laptop',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      paired
                          ? (s?.os.split(' (').first ?? 'Windows')
                          : 'No computer paired yet',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppTheme.secondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    color: color,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          if (lines.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final l in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  l,
                  style: const TextStyle(
                    color: AppTheme.secondary,
                    fontSize: 12,
                  ),
                ),
              ),
          ],
          if (link.errorMessage != null && !link.isConnected) ...[
            const SizedBox(height: 8),
            Text(
              link.errorMessage!,
              style: const TextStyle(color: AppTheme.warning, fontSize: 12),
            ),
          ],
          if (!link.isConnected) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed:
                    (link.state == LinkState.unpaired ||
                        link.state == LinkState.authFailed)
                    ? onPair
                    : onReconnect,
                icon: Icon(
                  (link.state == LinkState.unpaired ||
                          link.state == LinkState.authFailed)
                      ? Icons.link_rounded
                      : Icons.refresh_rounded,
                ),
                label: Text(
                  (link.state == LinkState.unpaired ||
                          link.state == LinkState.authFailed)
                      ? 'Pair a device'
                      : 'Reconnect now',
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: AppTheme.onPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
