import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/laplink_discovery_service.dart';
import '../services/laplink_service.dart';
import '../services/laplink_storage_service.dart';
import '../services/laplink_websocket_service.dart';
import '../theme/app_theme.dart';
import '../wigets/confirm_dialog.dart';
import 'pairing_screen.dart';

class SettingsScreen extends StatefulWidget {
  /// True when shown as a tab of the dashboard (nothing to pop after un-pairing).
  final bool embedded;
  const SettingsScreen({super.key, this.embedded = false});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final link = LaplinkWebSocketService.instance;
  final _storage = LaplinkStorageService();
  final _host = TextEditingController();
  final _port = TextEditingController();
  bool _autoReconnect = true;
  String? _deviceId;
  String? _deviceName;
  int _quality = 50;
  double _scale = 0.5;
  int _fps = 10;
  List<Map<String, dynamic>> _roots = [];
  bool _scanning = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final h = await _storage.getHost();
    final p = await _storage.getPort();
    final ar = await _storage.getAutoReconnect();
    final id = await _storage.getDeviceId();
    final name = await _storage.getDeviceName();
    final sp = await _storage.getScreenPrefs();
    if (!mounted) return;
    setState(() {
      _host.text = h;
      _port.text = '$p';
      _autoReconnect = ar;
      _deviceId = id;
      _deviceName = name;
      _quality = sp.quality;
      _scale = sp.scale;
      _fps = sp.fps;
    });
    if (link.isConnected) {
      try {
        final r = await link.request('files.list', {'path': ''});
        if (mounted)
          setState(
            () => _roots = ((r['entries'] as List?) ?? const [])
                .cast<Map<String, dynamic>>(),
          );
      } catch (_) {}
    }
  }

  Future<void> _saveServer() async {
    final port = int.tryParse(_port.text.trim());
    if (_host.text.trim().isEmpty || port == null || port < 1 || port > 65535) {
      showMessage(context, 'Enter a valid IP address and port.');
      return;
    }
    await _storage.saveServer(_host.text.trim(), port);
    await link.reconnectNow();
    if (mounted) showMessage(context, 'Address saved – reconnecting');
  }

  Future<void> _test() async {
    try {
      final h = await LaplinkService().getHealth(
        baseUrl: 'http://${_host.text.trim()}:${_port.text.trim()}',
      );
      if (mounted) showMessage(context, 'Reachable: ${h['device']}');
    } catch (_) {
      if (mounted)
        showMessage(context, 'Laptop not reachable at this address.');
    }
  }

  Future<void> _scan() async {
    setState(() => _scanning = true);
    final found = await LaplinkDiscoveryService().scan();
    if (!mounted) return;
    setState(() {
      _scanning = false;
      if (found.isNotEmpty) {
        _host.text = found.first.host;
        _port.text = '${found.first.port}';
      }
    });
    showMessage(
      context,
      found.isEmpty
          ? 'No laptop found. Enter the IP manually.'
          : 'Found ${found.first.name} – tap Save',
    );
  }

  Future<void> _unpair() async {
    final ok = await confirmAction(
      context,
      title: 'Unpair this phone?',
      message: 'The laptop will forget this phone. You will need a new PIN to pair again.',
      confirmLabel: 'Unpair',
    );
    if (!ok) return;
    await link.unpair();
    if (mounted && !widget.embedded) Navigator.pop(context);
  }

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    super.dispose();
  }

  Widget _section(String t) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 8),
    child: Text(
      t.toUpperCase(),
      style: const TextStyle(
        fontSize: 11,
        letterSpacing: 1.4,
        fontWeight: FontWeight.bold,
        color: AppTheme.secondary,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
        children: [
          _section('Connection'),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _host,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Laptop IP address',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _port,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Port',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              FilledButton(
                onPressed: _saveServer,
                child: const Text('Save & reconnect'),
              ),
              OutlinedButton(onPressed: _test, child: const Text('Test')),
              OutlinedButton.icon(
                onPressed: _scanning ? null : _scan,
                icon: const Icon(Icons.wifi_find_rounded),
                label: Text(_scanning ? 'Searching…' : 'Find on network'),
              ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Reconnect automatically'),
            subtitle: const Text(
              'Retries with increasing delays when the link drops',
            ),
            value: _autoReconnect,
            onChanged: (v) async {
              await _storage.setAutoReconnect(v);
              setState(() => _autoReconnect = v);
            },
          ),
          _section('Screen quality (defaults)'),
          Text('Image quality: $_quality'),
          Slider(
            min: 20,
            max: 90,
            divisions: 14,
            value: _quality.toDouble(),
            onChanged: (v) => setState(() => _quality = v.round()),
            onChangeEnd: (_) =>
                _storage.saveScreenPrefs(_quality, _scale, _fps),
          ),
          Text('Resolution: ${(_scale * 100).round()}%'),
          Slider(
            min: 0.3,
            max: 1.0,
            divisions: 7,
            value: _scale,
            onChanged: (v) => setState(() => _scale = v),
            onChangeEnd: (_) =>
                _storage.saveScreenPrefs(_quality, _scale, _fps),
          ),
          Text('Frame rate: $_fps fps'),
          Slider(
            min: 2,
            max: 15,
            divisions: 13,
            value: _fps.toDouble(),
            onChanged: (v) => setState(() => _fps = v.round()),
            onChangeEnd: (_) =>
                _storage.saveScreenPrefs(_quality, _scale, _fps),
          ),
          _section('Device'),
          _info('This phone', _deviceName ?? 'Not paired'),
          _info('Device ID', _deviceId ?? '—'),
          _info('Laptop', link.laptopName ?? '—'),
          _info('Status', link.state.name),
          _section('File access (set on the laptop)'),
          if (_roots.isEmpty)
            const Text(
              'Connect to see the folders the laptop allows.',
              style: TextStyle(color: AppTheme.secondary, fontSize: 12),
            )
          else
            for (final r in _roots)
              _info(
                r['name'] as String,
                r['writable'] == true ? 'read / write' : 'read only',
              ),
          const SizedBox(height: 4),
          const Text(
            'Allowed folders are defined in %APPDATA%\\LAPLINK\\config.json on the laptop.',
            style: TextStyle(color: AppTheme.secondary, fontSize: 11),
          ),
          _section('Security'),
          const Text(
            'Access needs a one-time PIN and a revocable token stored in this phone\'s secure storage. '
            'Traffic is not yet encrypted (plain HTTP/WS on your LAN): only use LAPLINK on a Wi-Fi network you trust. '
            'Never expose port 8765 to the internet. Phones that stay unused for 90 days are forgotten by the laptop.',
            style: TextStyle(color: AppTheme.secondary, fontSize: 12),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const PairingScreen()),
                  ).then((_) => _load()),
                  icon: const Icon(Icons.link_rounded),
                  label: const Text('Re-pair'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _deviceId == null ? null : _unpair,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.danger,
                  ),
                  icon: const Icon(Icons.link_off_rounded),
                  label: const Text('Unpair'),
                ),
              ),
            ],
          ),
          _section('About'),
          _info('LAPLINK app', 'v2.0.0 · protocol 1'),
          _info('Laptop agent', link.agentVersion ?? '—'),
        ],
      ),
    );
  }

  Widget _info(String k, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Text(
          k,
          style: const TextStyle(color: AppTheme.secondary, fontSize: 12),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            v,
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 13),
          ),
        ),
      ],
    ),
  );
}
