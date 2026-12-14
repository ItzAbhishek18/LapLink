import 'package:flutter/material.dart';

import '../../core/networking/connection_service.dart';
import '../../core/services/prefs.dart';
import '../../shared/themes/app_theme.dart';
import '../../shared/widgets/common.dart';

class KeyboardScreen extends StatefulWidget {
  const KeyboardScreen({super.key});
  @override
  State<KeyboardScreen> createState() => _KeyboardScreenState();
}

class _KeyboardScreenState extends State<KeyboardScreen> {
  final link = ConnectionService.instance;
  final _text = TextEditingController();
  final Set<String> _mods = {};
  String _prev = '';

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _key(String k, [List<String>? extra]) async {
    final mods = {..._mods, ...?extra}.toList();
    setState(() => _mods.clear());
    await run(context, 'keyboard', 'press', {
      'key': k,
      if (mods.isNotEmpty) 'modifiers': mods,
    });
  }

  Future<void> _send() async {
    final t = _text.text;
    if (t.isEmpty) return;
    for (var i = 0; i < t.length; i += 400) {
      final ok = await run(context, 'keyboard', 'text', {
        'text': t.substring(i, i + 400 > t.length ? t.length : i + 400),
      });
      if (ok == null) return;
    }
    _text.clear();
    _prev = '';
  }

  /// Live mode: only the difference since the previous value is sent (typed characters or backspaces).
  void _live(String now) {
    if (!Prefs.instance.liveTyping) return;
    if (now.length > _prev.length && now.startsWith(_prev)) {
      link.fire('keyboard', 'text', {'text': now.substring(_prev.length)});
    } else if (now.length < _prev.length && _prev.startsWith(now)) {
      for (var i = 0; i < _prev.length - now.length; i++) {
        link.fire('keyboard', 'press', {'key': 'backspace'});
      }
    }
    _prev = now;
  }

  Widget _k(String label, String key, [List<String>? mods]) =>
      OutlinedButton(onPressed: () => _key(key, mods), child: Text(label));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Keyboard')),
    body: NeedsConnection(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _text,
            minLines: 1,
            maxLines: 4,
            onChanged: _live,
            decoration: InputDecoration(
              hintText: Prefs.instance.liveTyping
                  ? 'Typing goes straight to the laptop'
                  : 'Type here, then Send',
              suffixIcon: Prefs.instance.liveTyping
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.send_rounded),
                      onPressed: _send,
                    ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    if (_text.text.isEmpty) return;
                    if (await run(context, 'clipboard', 'paste', {
                          'text': _text.text,
                        }, 'Pasted on the laptop') !=
                        null)
                      _text.clear();
                  },
                  icon: const Icon(Icons.content_paste_go_rounded),
                  label: const Text('Paste (long text)'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.tonal(
                  onPressed: () => _key('enter'),
                  child: const Text('Enter'),
                ),
              ),
            ],
          ),
          const Text(
            '"Paste" uses the laptop clipboard (needs clipboard sync enabled) and restores it afterwards. It is the most reliable way to enter long or unusual text.',
            style: TextStyle(color: AppTheme.secondary, fontSize: 11),
          ),
          const SectionLabel('Modifiers (apply to the next key)'),
          Wrap(
            spacing: 8,
            children: [
              for (final m in const ['ctrl', 'alt', 'shift', 'win'])
                FilterChip(
                  label: Text(
                    m == 'win' ? 'Win' : m[0].toUpperCase() + m.substring(1),
                  ),
                  selected: _mods.contains(m),
                  onSelected: (v) =>
                      setState(() => v ? _mods.add(m) : _mods.remove(m)),
                ),
            ],
          ),
          const SectionLabel('Keys'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _k('Esc', 'escape'),
              _k('Tab', 'tab'),
              _k('Backspace', 'backspace'),
              _k('Delete', 'delete'),
              _k('Space', 'space'),
              _k('←', 'left'),
              _k('↑', 'up'),
              _k('↓', 'down'),
              _k('→', 'right'),
              _k('Home', 'home'),
              _k('End', 'end'),
              _k('PgUp', 'pageup'),
              _k('PgDn', 'pagedown'),
              _k('Ins', 'insert'),
              _k('Win', 'win'),
              _k('Menu', 'menu'),
              _k('PrtSc', 'printscreen'),
            ],
          ),
          const SectionLabel('Function keys'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (var i = 1; i <= 12; i++) _k('F$i', 'f$i')],
          ),
          const SectionLabel('Shortcuts'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _k('Copy', 'c', ['ctrl']),
              _k('Paste', 'v', ['ctrl']),
              _k('Cut', 'x', ['ctrl']),
              _k('Undo', 'z', ['ctrl']),
              _k('Select all', 'a', ['ctrl']),
              _k('Save', 's', ['ctrl']),
              _k('Find', 'f', ['ctrl']),
              _k('New tab', 't', ['ctrl']),
              _k('Close tab', 'w', ['ctrl']),
              _k('Alt+Tab', 'tab', ['alt']),
              _k('Task view', 'tab', ['win']),
              _k('Desktop', 'd', ['win']),
              _k('Explorer', 'e', ['win']),
              _k('Task Manager', 'escape', ['ctrl', 'shift']),
              _k('Close window', 'f4', ['alt']),
              _k('Screenshot', 's', ['win', 'shift']),
            ],
          ),
        ],
      ),
    ),
  );
}
