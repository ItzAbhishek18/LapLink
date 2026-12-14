import 'package:flutter/material.dart';

import '../models/trusted_device.dart';
import '../services/laplink_websocket_service.dart';
import '../theme/app_theme.dart';
import '../wigets/confirm_dialog.dart';

/// Devices section: the phones trusted by this laptop, with rename / revoke, plus the
/// laptop's recent security history. All data is read from the laptop on demand.
class DevicesScreen extends StatefulWidget {
  /// True while this tab is visible; data is only fetched then.
  final bool active;
  const DevicesScreen({super.key, this.active = true});

  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  final link = LaplinkWebSocketService.instance;
  List<TrustedDevice> _devices = [];
  List<AuditEvent> _events = [];
  bool _loading = false;
  bool _loaded = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    link.addListener(_onLink);
    _maybeLoad();
  }

  @override
  void didUpdateWidget(covariant DevicesScreen old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _load(); // refresh each time the tab is opened
  }

  @override
  void dispose() {
    link.removeListener(_onLink);
    super.dispose();
  }

  void _onLink() {
    if (!mounted) return;
    if (link.isConnected && !_loaded && widget.active) _load();
    setState(() {});
  }

  void _maybeLoad() {
    if (widget.active && link.isConnected) _load();
  }

  Future<void> _load() async {
    if (!link.isConnected || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await link.request('devices.list');
      final e = await link.request('audit.recent', {'limit': 30});
      if (!mounted) return;
      setState(() {
        _devices = TrustedDevice.listFromPayload(d);
        _events = AuditEvent.listFromPayload(e);
        _loaded = true;
      });
    } on LaplinkException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _rename(TrustedDevice d) async {
    final c = TextEditingController(text: d.name);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename device'),
        content: TextField(controller: c, autofocus: true, maxLength: 40),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Rename')),
        ],
      ),
    );
    c.dispose();
    if (name == null || name.isEmpty || name == d.name) return;
    try {
      await link.request('devices.rename', {'device_id': d.id, 'name': name});
      await _load();
    } on LaplinkException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  Future<void> _revoke(TrustedDevice d) async {
    final ok = await confirmAction(
      context,
      title: 'Revoke "${d.name}"?',
      message: 'This phone is disconnected immediately and must be paired again with a new PIN.',
      confirmLabel: 'Revoke',
    );
    if (!ok) return;
    try {
      await link.request('devices.revoke', {'device_id': d.id, 'confirm': true});
      await _load();
      if (mounted) showMessage(context, '"${d.name}" can no longer connect');
    } on LaplinkException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Devices'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: link.isConnected && !_loading ? _load : null,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _body(),
    );
  }

  Widget _body() {
    if (!link.isConnected && !_loaded) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Connect to a laptop to manage its trusted devices.',
              textAlign: TextAlign.center, style: TextStyle(color: AppTheme.secondary)),
        ),
      );
    }
    return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
      if (!link.isConnected)
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Text('Connection lost – showing last known data', style: TextStyle(color: AppTheme.warning)),
        ),
      if (_loading) const LinearProgressIndicator(minHeight: 2),
      if (_error != null)
        Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(_error!, style: const TextStyle(color: AppTheme.danger))),
      _section('This laptop'),
      _card([
        _row('Name', link.laptopName ?? '—'),
        _row('Agent version', link.agentVersion ?? '—'),
        _row('Signed in as', link.authorizedDevice ?? '—'),
      ]),
      _section('Trusted phones'),
      if (_devices.isEmpty && _loaded)
        const Text('No phones are paired.', style: TextStyle(color: AppTheme.secondary)),
      for (final d in _devices) _deviceTile(d),
      const SizedBox(height: 6),
      const Text(
        'To add another phone, run  python -m laplink_agent pin  on the laptop, then use '
        '"Pair a device" on that phone. Phones you have not used for 90 days are removed automatically.',
        style: TextStyle(color: AppTheme.secondary, fontSize: 11),
      ),
      _section('Recent security events'),
      if (_events.isEmpty && _loaded)
        const Text('Nothing recorded yet.', style: TextStyle(color: AppTheme.secondary)),
      for (final e in _events) _eventRow(e),
    ]);
  }

  Widget _deviceTile(TrustedDevice d) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: ListTile(
        leading: Icon(Icons.smartphone_rounded, color: d.online ? AppTheme.success : AppTheme.secondary),
        title: Row(children: [
          Flexible(child: Text(d.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
          if (d.isCurrent)
            Container(
              margin: const EdgeInsets.only(left: 8),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: AppTheme.primary.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(10)),
              child: const Text('THIS PHONE', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppTheme.primary)),
            ),
        ]),
        subtitle: Text(
          d.online ? 'Connected now' : 'Last seen ${formatAgo(d.lastSeen)}',
          style: const TextStyle(fontSize: 11, color: AppTheme.secondary),
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (v) {
            if (v == 'rename') _rename(d);
            if (v == 'revoke') _revoke(d);
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'rename', child: Text('Rename')),
            if (!d.isCurrent) const PopupMenuItem(value: 'revoke', child: Text('Revoke access')),
          ],
        ),
      ),
    );
  }

  Widget _eventRow(AuditEvent e) {
    final who = [if (e.device != null) e.device!, if (e.ip != null) e.ip!].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(e.ok ? Icons.check_circle_outline_rounded : Icons.error_outline_rounded,
            size: 16, color: e.ok ? AppTheme.secondary : AppTheme.danger),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(e.description, style: const TextStyle(fontSize: 13)),
            if (who.isNotEmpty) Text(who, style: const TextStyle(fontSize: 11, color: AppTheme.secondary)),
          ]),
        ),
        Text(formatAgo(e.time), style: const TextStyle(fontSize: 11, color: AppTheme.secondary)),
      ]),
    );
  }

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 8),
        child: Text(t.toUpperCase(),
            style: const TextStyle(fontSize: 11, letterSpacing: 1.4, fontWeight: FontWeight.bold, color: AppTheme.secondary)),
      );

  Widget _card(List<Widget> children) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.border),
        ),
        child: Column(children: children),
      );

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Text(k, style: const TextStyle(color: AppTheme.secondary, fontSize: 12)),
          const Spacer(),
          Flexible(child: Text(v, textAlign: TextAlign.right, style: const TextStyle(fontSize: 13))),
        ]),
      );
}
