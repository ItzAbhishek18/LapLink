import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/laplink_discovery_service.dart';
import '../services/laplink_pairing_service.dart';
import '../services/laplink_storage_service.dart';
import '../services/laplink_websocket_service.dart';
import '../theme/app_theme.dart';

class PairingScreen extends StatefulWidget {
  const PairingScreen({super.key});

  @override
  State<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends State<PairingScreen> {
  final _pin = TextEditingController();
  final _host = TextEditingController();
  final _port = TextEditingController();
  final _name = TextEditingController(text: 'My Android Phone');
  final _storage = LaplinkStorageService();
  final _pairing = LaplinkPairingService();

  String? _error;
  String? _info;
  bool _busy = false;
  bool _scanning = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final h = await _storage.getHost();
    final p = await _storage.getPort();
    if (!mounted) return;
    setState(() {
      _host.text = h;
      _port.text = '$p';
    });
  }

  Future<void> _scan() async {
    setState(() {
      _scanning = true;
      _error = null;
      _info = null;
    });
    final found = await LaplinkDiscoveryService().scan();
    if (!mounted) return;
    setState(() {
      _scanning = false;
      if (found.isEmpty) {
        _info = 'No laptop answered. Enter its IP address manually.';
      } else {
        _host.text = found.first.host;
        _port.text = '${found.first.port}';
        _info = 'Found ${found.first.name} at ${found.first.host}';
      }
    });
  }

  Future<void> _pair() async {
    final pin = _pin.text.trim();
    final host = _host.text.trim();
    final port = int.tryParse(_port.text.trim());
    if (!RegExp(r'^\d{6}$').hasMatch(pin)) {
      setState(() => _error = 'Enter the 6-digit PIN shown on the laptop.');
      return;
    }
    if (host.isEmpty || port == null || port < 1 || port > 65535) {
      setState(() => _error = 'Enter a valid laptop IP address and port.');
      return;
    }
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Enter a name for this phone.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await _pairing.pair(
        pin: pin,
        deviceName: _name.text.trim(),
        host: host,
        port: port,
      );
      await LaplinkWebSocketService.instance.start();
      if (mounted) Navigator.pop(context, true);
    } on PairingException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Pairing failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _pin.dispose();
    _host.dispose();
    _port.dispose();
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pair with laptop')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              '1. Start the LAPLINK agent on the laptop.\n'
              '2. Enter the 6-digit PIN it shows (or run  python -m laplink_agent pin).',
              style: TextStyle(color: AppTheme.secondary, fontSize: 13),
            ),
            const SizedBox(height: 18),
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
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _scanning || _busy ? null : _scan,
                icon: _scanning
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.wifi_find_rounded),
                label: Text(
                  _scanning ? 'Searching…' : 'Find laptop on this network',
                ),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _name,
              maxLength: 40,
              decoration: const InputDecoration(
                labelText: 'Name of this phone',
                border: OutlineInputBorder(),
              ),
            ),
            TextField(
              controller: _pin,
              keyboardType: TextInputType.number,
              maxLength: 6,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(fontSize: 24, letterSpacing: 8),
              decoration: const InputDecoration(
                labelText: '6-digit pairing PIN',
                border: OutlineInputBorder(),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  _error!,
                  style: const TextStyle(color: AppTheme.danger),
                ),
              ),
            if (_info != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  _info!,
                  style: const TextStyle(color: AppTheme.success),
                ),
              ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _pair,
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: AppTheme.onPrimary,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: Text(_busy ? 'Pairing…' : 'Pair device'),
            ),
          ],
        ),
      ),
    );
  }
}
