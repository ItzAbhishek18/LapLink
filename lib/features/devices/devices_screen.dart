import 'package:flutter/material.dart';

import '../../core/models/entities.dart';
import '../../core/networking/connection_service.dart';
import '../../core/networking/protocol.dart';
import '../../core/services/device_registry.dart';
import '../../core/utils/format.dart';
import '../../shared/themes/app_theme.dart';
import '../../shared/widgets/common.dart';
import '../pairing/pairing_screen.dart';

/// Devices: (1) the laptops this phone can control, (2) the phones the active laptop trusts, (3) its security history.
class DevicesScreen extends StatefulWidget {
  final bool active;
  const DevicesScreen({super.key, this.active = true});
  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  final link = ConnectionService.instance;
  final reg = DeviceRegistry.instance;
  List<TrustedDevice> _phones = [];
  List<AuditEvent> _events = [];
  bool _loading = false, _loaded = false;
  String? _err;

  @override
  void initState() {
    super.initState();
    link.addListener(_onLink);
    if (widget.active) _load();
  }

  @override
  void didUpdateWidget(covariant DevicesScreen o) {
    super.didUpdateWidget(o);
    if (widget.active && !o.active) _load();
  }

  @override
  void dispose() {
    link.removeListener(_onLink);
    super.dispose();
  }

  void _onLink() {
    if (mounted && link.isConnected && !_loaded && widget.active) _load();
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    reg.probeAll();
    if (!link.isConnected || _loading) return;
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      final d = await link.call('devices', 'list');
      final e = await link.call('audit', 'recent', {'limit': 30});
      if (!mounted) return;
      setState(() {
        _phones = ((d['devices'] as List?) ?? const [])
            .map(
              (x) => TrustedDevice.fromJson((x as Map).cast<String, dynamic>()),
            )
            .toList();
        _events = ((e['events'] as List?) ?? const [])
            .map((x) => AuditEvent.fromJson((x as Map).cast<String, dynamic>()))
            .toList();
        _loaded = true;
      });
    } on LaplinkException catch (e) {
      if (mounted) setState(() => _err = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<String?> _ask(String title, String initial) async {
    final c = TextEditingController(text: initial);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, autofocus: true, maxLength: 40),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    c.dispose();
    return (v == null || v.isEmpty) ? null : v;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Devices'),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          icon: const Icon(Icons.refresh_rounded),
          onPressed: _loading ? null : _load,
        ),
      ],
    ),
    body: ListenableBuilder(
      listenable: reg,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          const SectionLabel('My laptops'),
          for (final p in reg.profiles)
            AppCard(
              padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
              child: Row(
                children: [
                  Icon(
                    Icons.laptop_rounded,
                    color: p.agentId == reg.activeId
                        ? AppTheme.primary
                        : AppTheme.secondary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                p.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (p.agentId == reg.activeId) ...[
                              const SizedBox(width: 8),
                              p.agentId == reg.activeId
                                  ? StatusPill(link.state)
                                  : const SizedBox.shrink(),
                            ],
                          ],
                        ),
                        Text(
                          '${p.host}:${p.port}  ·  ${reg.reachable[p.agentId] == null ? 'checking…' : (reg.reachable[p.agentId]! ? 'reachable' : 'not reachable now')}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.secondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    onSelected: (v) async {
                      if (v == 'use') {
                        await reg.switchTo(p.agentId);
                        _loaded = false;
                        _load();
                      }
                      if (v == 'rename') {
                        final n = await _ask('Rename laptop', p.label);
                        if (n != null) await reg.rename(p.agentId, n);
                      }
                      if (v == 'remove' &&
                          await confirmAction(
                            context,
                            title: 'Remove "${p.label}"?',
                            message: 'This phone is unpaired from that laptop and forgets its keys. You can pair again later.',
                            confirmLabel: 'Remove',
                          )) {
                        await reg.remove(p.agentId);
                      }
                    },
                    itemBuilder: (_) => [
                      if (p.agentId != reg.activeId)
                        const PopupMenuItem(
                          value: 'use',
                          child: Text('Switch to this laptop'),
                        ),
                      const PopupMenuItem(
                        value: 'rename',
                        child: Text('Rename'),
                      ),
                      const PopupMenuItem(
                        value: 'remove',
                        child: Text('Remove'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          OutlinedButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const PairingScreen()),
            ),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add laptop'),
          ),
          if (_err != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _err!,
                style: const TextStyle(color: AppTheme.danger),
              ),
            ),
          if (link.isConnected || _loaded) ...[
            SectionLabel(
              'Phones trusted by ${link.profile?.label ?? 'this laptop'}',
            ),
            for (final d in _phones)
              AppCard(
                padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
                child: Row(
                  children: [
                    Icon(
                      Icons.smartphone_rounded,
                      color: d.online ? AppTheme.success : AppTheme.secondary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  d.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (d.isCurrent)
                                const Padding(
                                  padding: EdgeInsets.only(left: 8),
                                  child: Text(
                                    'THIS PHONE',
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.primary,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          Text(
                            d.online
                                ? 'Connected now'
                                : 'Last seen ${formatAgo(d.lastSeen)}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppTheme.secondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    PopupMenuButton<String>(
                      onSelected: (v) async {
                        if (v == 'rename') {
                          final n = await _ask('Rename phone', d.name);
                          if (n != null && mounted) {
                            await run(context, 'devices', 'rename', {
                              'device_id': d.id,
                              'name': n,
                            });
                            _load();
                          }
                        } else if (v == 'revoke' &&
                            await confirmAction(
                              context,
                              title: 'Revoke "${d.name}"?',
                              message: 'That phone is disconnected immediately and must pair again with a new PIN.',
                              confirmLabel: 'Revoke',
                            )) {
                          if (mounted) {
                            await run(context, 'devices', 'revoke', {
                              'device_id': d.id,
                              'confirm': true,
                            }, 'Access revoked');
                            _load();
                          }
                        }
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: 'rename',
                          child: Text('Rename'),
                        ),
                        if (!d.isCurrent)
                          const PopupMenuItem(
                            value: 'revoke',
                            child: Text('Revoke access'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            const Text(
              'To add another phone run  python -m laplink_agent pair  on the laptop. Phones unused for 90 days are removed automatically.',
              style: TextStyle(color: AppTheme.secondary, fontSize: 11),
            ),
            const SectionLabel('Recent security events'),
            if (_events.isEmpty && _loaded)
              const Text(
                'Nothing recorded yet.',
                style: TextStyle(color: AppTheme.secondary),
              ),
            for (final e in _events)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      e.ok
                          ? Icons.check_circle_outline_rounded
                          : Icons.error_outline_rounded,
                      size: 16,
                      color: e.ok ? AppTheme.secondary : AppTheme.danger,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            e.description,
                            style: const TextStyle(fontSize: 13),
                          ),
                          if (e.device != null || e.ip != null)
                            Text(
                              [
                                if (e.device != null) e.device!,
                                if (e.ip != null) e.ip!,
                              ].join(' · '),
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppTheme.secondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Text(
                      formatAgo(e.time),
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.secondary,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    ),
  );
}
