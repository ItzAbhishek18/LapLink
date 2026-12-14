import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/models/device_profile.dart';
import '../../core/networking/discovery.dart';
import '../../core/networking/pairing_service.dart';
import '../../core/networking/pinned_http.dart';
import '../../core/networking/protocol.dart';
import '../../core/services/device_registry.dart';
import '../../core/utils/format.dart';
import '../../core/utils/pair_uri.dart';
import '../../shared/themes/app_theme.dart';
import '../../shared/widgets/common.dart';

/// Pair with a laptop by QR code (certificate pinned from the code) or by PIN (certificate confirmed by the user).
class PairingScreen extends StatefulWidget {
  final bool firstRun;
  const PairingScreen({super.key, this.firstRun = false});
  @override
  State<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends State<PairingScreen> {
  final _host = TextEditingController(),
      _port = TextEditingController(text: '8765'),
      _pin = TextEditingController(),
      _name = TextEditingController(text: 'My phone');
  bool _scanning = false, _busy = false, _tls = true;
  String? _error;
  List<FoundLaptop> _found = [];
  bool _finding = false;

  @override
  void dispose() {
    for (final c in [_host, _port, _pin, _name]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _find() async {
    setState(() => _finding = true);
    final r = await discoverLaptops();
    if (mounted)
      setState(() {
        _found = r;
        _finding = false;
      });
  }

  Future<void> _finish(DeviceProfile p) async {
    await DeviceRegistry.instance.add(p);
    if (mounted && !widget.firstRun) Navigator.pop(context);
  }

  Future<void> _fromQr(String raw) async {
    final link = PairLink.parse(raw);
    if (link == null) {
      setState(() {
        _error = 'That QR code is not a LAPLINK pairing code.';
        _scanning = false;
      });
      return;
    }
    setState(() {
      _scanning = false;
      _busy = true;
      _error = null;
    });
    try {
      final p = await PairingService().pair(
        host: link.host,
        port: link.port,
        tls: link.tls,
        fingerprint: link.fingerprint,
        pin: link.pin,
        phoneName: _name.text.trim().isEmpty ? 'My phone' : _name.text.trim(),
      );
      await _finish(p);
    } on LaplinkException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _manual() async {
    final host = _host.text.trim();
    final port = int.tryParse(_port.text.trim());
    if (host.isEmpty ||
        port == null ||
        !RegExp(r'^\d{6}$').hasMatch(_pin.text.trim())) {
      setState(
        () => _error = 'Enter the laptop address, port and the 6-digit PIN.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      var fp = '';
      if (_tls) {
        final seen = await probeFingerprint(host, port);
        if (seen == null)
          throw const LaplinkException(
            'network',
            'Could not open a secure connection to the laptop.',
          );
        if (!mounted) return;
        final ok = await confirmAction(
          context,
          title: 'Check the certificate',
          message:
              'The laptop should show this code in its console (or when you run "pair"):\n\n${shortFingerprint(seen)}\n\nOnly continue if the codes are identical. Scanning the QR code does this check for you.',
          confirmLabel: 'They match',
          danger: false,
        );
        if (!ok) {
          setState(() => _busy = false);
          return;
        }
        fp = seen;
      }
      final p = await PairingService().pair(
        host: host,
        port: port,
        tls: _tls,
        fingerprint: fp,
        pin: _pin.text.trim(),
        phoneName: _name.text.trim().isEmpty ? 'My phone' : _name.text.trim(),
      );
      await _finish(p);
    } on LaplinkException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.firstRun ? 'Welcome to LAPLINK' : 'Add a laptop'),
      ),
      body: _scanning
          ? Stack(
              children: [
                MobileScanner(
                  onDetect: (cap) {
                    final v = cap.barcodes.isEmpty
                        ? null
                        : cap.barcodes.first.rawValue;
                    if (v != null && _scanning) _fromQr(v);
                  },
                ),
                Positioned(
                  top: 16,
                  left: 16,
                  right: 16,
                  child: AppCard(
                    child: const Text(
                      'Point the camera at the QR code shown by "python -m laplink_agent pair" on your laptop.',
                    ),
                  ),
                ),
                Positioned(
                  bottom: 24,
                  left: 24,
                  right: 24,
                  child: FilledButton.tonal(
                    onPressed: () => setState(() => _scanning = false),
                    child: const Text('Cancel'),
                  ),
                ),
              ],
            )
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (widget.firstRun) ...[
                  Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(22),
                      child: Image.asset(
                        'assets/images/laplink_logo.png',
                        width: 96,
                        height: 96,
                        errorBuilder: (_, __, ___) => const Icon(
                          Icons.devices_rounded,
                          size: 72,
                          color: AppTheme.primary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Center(
                    child: Text(
                      'One app. Complete laptop control.',
                      style: TextStyle(color: AppTheme.secondary),
                    ),
                  ),
                  const SizedBox(height: 18),
                ],
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '1. On your laptop',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Start the LAPLINK agent, then run:\n    python -m laplink_agent pair',
                        style: TextStyle(
                          color: AppTheme.secondary,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        '2. On this phone',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _name,
                        decoration: const InputDecoration(
                          labelText: 'Name of this phone',
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _busy
                              ? null
                              : () => setState(() {
                                  _scanning = true;
                                  _error = null;
                                }),
                          icon: const Icon(Icons.qr_code_scanner_rounded),
                          label: const Text('Scan QR code'),
                        ),
                      ),
                    ],
                  ),
                ),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Laptops on this Wi-Fi',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          TextButton(
                            onPressed: _finding ? null : _find,
                            child: Text(_finding ? 'Searching…' : 'Search'),
                          ),
                        ],
                      ),
                      for (final f in _found)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.laptop_rounded),
                          title: Text(f.name),
                          subtitle: Text('${f.host}:${f.port}'),
                          onTap: () => setState(() {
                            _host.text = f.host;
                            _port.text = '${f.port}';
                            _tls = f.tls;
                          }),
                        ),
                      if (_found.isEmpty && !_finding)
                        const Text(
                          'Tap Search to look for laptops, or type the address below.',
                          style: TextStyle(
                            color: AppTheme.secondary,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Pair with a PIN',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: TextField(
                              controller: _host,
                              decoration: const InputDecoration(
                                labelText: 'Laptop address',
                                isDense: true,
                              ),
                              keyboardType: TextInputType.url,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _port,
                              decoration: const InputDecoration(
                                labelText: 'Port',
                                isDense: true,
                              ),
                              keyboardType: TextInputType.number,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _pin,
                        decoration: const InputDecoration(
                          labelText: '6-digit PIN',
                          isDense: true,
                        ),
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _tls,
                        onChanged: (v) => setState(() => _tls = v),
                        title: const Text('Encrypted connection (recommended)'),
                        subtitle: const Text(
                          'Turn off only if the laptop agent has tls_enabled = false',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _busy ? null : _manual,
                          child: _busy
                              ? const SizedBox(
                                  height: 18,
                                  width: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Pair'),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      _error!,
                      style: const TextStyle(color: AppTheme.danger),
                    ),
                  ),
                if (!widget.firstRun) const SizedBox.shrink(),
              ],
            ),
    );
  }
}
