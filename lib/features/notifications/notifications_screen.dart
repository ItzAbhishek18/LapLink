import 'package:flutter/material.dart';

import '../../core/models/entities.dart';
import '../../core/networking/connection_service.dart';
import '../../core/utils/format.dart';
import '../../shared/themes/app_theme.dart';
import '../../shared/widgets/common.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final link = ConnectionService.instance;
  Map<String, bool> _on = {
    'battery': true,
    'connection': true,
    'transfer': true,
    'system': true,
  };
  bool _privacy = false;
  List<NotificationItem> _history = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!link.isConnected) return;
    try {
      final h = await link.call('notifications', 'history', {'limit': 50});
      final s = await link.call('notifications', 'settings');
      if (!mounted) return;
      setState(() {
        _history = ((h['items'] as List?) ?? const [])
            .map(
              (e) =>
                  NotificationItem.fromJson((e as Map).cast<String, dynamic>()),
            )
            .toList();
        _on = {
          ..._on,
          ...((s['enabled'] as Map?)?.cast<String, bool>() ?? const {}),
        };
        _privacy = s['privacy'] == true;
      });
    } catch (_) {}
  }

  Future<void> _set(Map<String, dynamic> p) async {
    await run(context, 'notifications', 'settings', p);
    _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Notifications'),
      actions: [
        IconButton(
          tooltip: 'Clear history',
          icon: const Icon(Icons.delete_sweep_outlined),
          onPressed: () async {
            await run(context, 'notifications', 'clear');
            link.inbox.clear();
            _load();
          },
        ),
      ],
    ),
    body: NeedsConnection(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          const SectionLabel('Alert types'),
          AppCard(
            child: Column(
              children: [
                for (final e in const {
                  'battery': 'Battery warnings',
                  'connection': 'Connection alerts',
                  'transfer': 'File transfers',
                  'system': 'System alerts',
                }.entries)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(e.value),
                    value: _on[e.key] ?? true,
                    onChanged: (v) => _set({e.key: v}),
                  ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Privacy mode'),
                  subtitle: const Text(
                    'Hide file and phone names in alerts',
                    style: TextStyle(fontSize: 11),
                  ),
                  value: _privacy,
                  onChanged: (v) => _set({'privacy': v}),
                ),
              ],
            ),
          ),
          const Text(
            'Alerts only arrive while LAPLINK is open and connected. Mirroring other Windows notifications is not supported.',
            style: TextStyle(color: AppTheme.secondary, fontSize: 11),
          ),
          const SectionLabel('History'),
          if (_history.isEmpty)
            const Text(
              'No notifications yet.',
              style: TextStyle(color: AppTheme.secondary),
            ),
          for (final n in _history)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                n.level == 'critical'
                    ? Icons.error_rounded
                    : (n.level == 'warning'
                          ? Icons.warning_amber_rounded
                          : Icons.info_outline_rounded),
                color: n.level == 'critical'
                    ? AppTheme.danger
                    : (n.level == 'warning'
                          ? AppTheme.warning
                          : AppTheme.secondary),
              ),
              title: Text(n.title),
              subtitle: Text(n.body),
              trailing: Text(
                formatAgo(n.time),
                style: const TextStyle(fontSize: 11, color: AppTheme.secondary),
              ),
            ),
        ],
      ),
    ),
  );
}
