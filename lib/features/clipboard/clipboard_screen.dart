import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/models/entities.dart';
import '../../core/networking/connection_service.dart';
import '../../core/networking/protocol.dart';
import '../../core/utils/format.dart';
import '../../shared/themes/app_theme.dart';
import '../../shared/widgets/common.dart';

/// Clipboard sync is OFF until you turn it on here. Nothing is read from either clipboard before that.
class ClipboardScreen extends StatefulWidget {
  const ClipboardScreen({super.key});
  @override
  State<ClipboardScreen> createState() => _ClipboardScreenState();
}

class _ClipboardScreenState extends State<ClipboardScreen> {
  final link = ConnectionService.instance;
  bool _enabled = false, _auto = false, _loaded = false;
  List<ClipItem> _items = [];
  final _manual = TextEditingController();
  dynamic _sub;

  @override
  void initState() {
    super.initState();
    _load();
    _sub = link.events.listen((e) async {
      if (e.module == 'clipboard' &&
          e.event == 'changed' &&
          _enabled &&
          _auto) {
        final t = e.payload['text'] as String?;
        if (t != null) {
          await Clipboard.setData(ClipboardData(text: t));
          if (mounted) {
            showMsg(context, 'Laptop clipboard copied to this phone');
            _load();
          }
        }
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _manual.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final s = await link.call('clipboard', 'settings');
      _enabled = s['enabled'] == true;
      _auto = s['auto_sync'] == true;
      if (_enabled) {
        final h = await link.call('clipboard', 'history');
        _items = ((h['items'] as List?) ?? const [])
            .map((e) => ClipItem.fromJson((e as Map).cast<String, dynamic>()))
            .toList();
      } else {
        _items = [];
      }
      if (mounted) setState(() => _loaded = true);
    } on LaplinkException catch (_) {}
  }

  Future<void> _toggle({bool? enabled, bool? auto}) async {
    if (enabled == true) {
      final ok = await confirmAction(
        context,
        title: 'Turn on clipboard sync?',
        message: 'Text you choose to send or fetch will travel between this phone and the laptop over the encrypted connection. Items from password managers that ask not to be shared are never sent. History keeps only what you sync with LAPLINK.',
        confirmLabel: 'Turn on',
        danger: false,
      );
      if (!ok) return;
    }
    await run(context, 'clipboard', 'settings', {
      if (enabled != null) 'enabled': enabled,
      if (auto != null) 'auto_sync': auto,
      'confirm': true,
    });
    _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Clipboard')),
    body: NeedsConnection(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          const SectionLabel('Sync settings'),
          AppCard(
            child: Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Clipboard sync'),
                  subtitle: const Text(
                    'Off by default. Nothing is read until you turn this on.',
                    style: TextStyle(fontSize: 11),
                  ),
                  value: _enabled,
                  onChanged: _loaded ? (v) => _toggle(enabled: v) : null,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Automatic sync (laptop → phone)'),
                  subtitle: const Text(
                    'New laptop copies appear on this phone while the app is open',
                    style: TextStyle(fontSize: 11),
                  ),
                  value: _auto,
                  onChanged: _enabled ? (v) => _toggle(auto: v) : null,
                ),
              ],
            ),
          ),
          if (_enabled) ...[
            const SectionLabel('Send to laptop'),
            AppCard(
              child: Column(
                children: [
                  TextField(
                    controller: _manual,
                    minLines: 1,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      hintText: 'Type text, or use your phone clipboard',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.content_paste_rounded),
                          label: const Text('Use phone clipboard'),
                          onPressed: () async {
                            final d = await Clipboard.getData('text/plain');
                            if (d?.text != null)
                              setState(() => _manual.text = d!.text!);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          icon: const Icon(Icons.upload_rounded),
                          label: const Text('Copy to laptop'),
                          onPressed: () async {
                            if (_manual.text.isEmpty) return;
                            if (await run(context, 'clipboard', 'set', {
                                  'text': _manual.text,
                                }, 'Copied to the laptop clipboard') !=
                                null)
                              _load();
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.keyboard_return_rounded),
                      label: const Text('Paste into the laptop now'),
                      onPressed: () async {
                        if (_manual.text.isNotEmpty)
                          await run(context, 'clipboard', 'paste', {
                            'text': _manual.text,
                          }, 'Pasted');
                      },
                    ),
                  ),
                ],
              ),
            ),
            const SectionLabel('Get from laptop'),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                icon: const Icon(Icons.download_rounded),
                label: const Text('Copy laptop clipboard to this phone'),
                onPressed: () async {
                  final r = await run(context, 'clipboard', 'get');
                  if (r == null) return;
                  if (r['text'] == null) {
                    if (mounted)
                      showMsg(
                        context,
                        (r['withheld'] ?? 'The laptop clipboard has no text')
                            as String,
                      );
                    return;
                  }
                  await Clipboard.setData(
                    ClipboardData(text: r['text'] as String),
                  );
                  if (mounted) showMsg(context, 'Copied to this phone');
                  _load();
                },
              ),
            ),
            SectionLabel('History (${_items.length})'),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _items.isEmpty
                    ? null
                    : () async {
                        await run(context, 'clipboard', 'clear_history');
                        _load();
                      },
                child: const Text('Clear history'),
              ),
            ),
            for (final i in _items)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  i.source == 'phone'
                      ? Icons.smartphone_rounded
                      : Icons.laptop_rounded,
                  color: AppTheme.secondary,
                ),
                title: Text(
                  i.text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${i.source == 'phone' ? 'From this phone' : 'From laptop'} · ${formatAgo(i.time)}',
                  style: const TextStyle(fontSize: 11),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Copy to this phone',
                      icon: const Icon(Icons.copy_rounded, size: 20),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: i.text));
                        if (mounted) showMsg(context, 'Copied');
                      },
                    ),
                    IconButton(
                      tooltip: 'Send to laptop',
                      icon: const Icon(Icons.upload_rounded, size: 20),
                      onPressed: () => run(context, 'clipboard', 'set', {
                        'text': i.text,
                      }, 'Sent to the laptop'),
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
