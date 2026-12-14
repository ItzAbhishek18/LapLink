import 'dart:async';

import 'package:flutter/material.dart';

import '../services/laplink_websocket_service.dart';
import '../theme/app_theme.dart';

class RemoteControlScreen extends StatelessWidget {
  final int initialTab;
  const RemoteControlScreen({super.key, this.initialTab = 0});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      initialIndex: initialTab,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Remote control'),
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.mouse_outlined), text: 'Touchpad'),
              Tab(icon: Icon(Icons.keyboard_outlined), text: 'Keyboard'),
              Tab(icon: Icon(Icons.volume_up_outlined), text: 'Media'),
            ],
          ),
        ),
        body: ListenableBuilder(
          listenable: LaplinkWebSocketService.instance,
          builder: (context, _) {
            final link = LaplinkWebSocketService.instance;
            return Column(
              children: [
                if (!link.isConnected)
                  Container(
                    width: double.infinity,
                    color: Colors.orange.withValues(alpha: 0.15),
                    padding: const EdgeInsets.all(8),
                    child: const Text(
                      'Connection lost – reconnecting…',
                      textAlign: TextAlign.center,
                    ),
                  ),
                const Expanded(
                  child: TabBarView(
                    physics: NeverScrollableScrollPhysics(),
                    children: [_TouchpadTab(), _KeyboardTab(), _MediaTab()],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- touchpad
class _TouchpadTab extends StatefulWidget {
  const _TouchpadTab();
  @override
  State<_TouchpadTab> createState() => _TouchpadTabState();
}

class _TouchpadTabState extends State<_TouchpadTab> {
  final link = LaplinkWebSocketService.instance;
  static const double _sensitivity = 1.8;
  double _accX = 0, _accY = 0, _scrollAcc = 0;
  Timer? _flush;

  @override
  void initState() {
    super.initState();
    // Batch finger movement into ~60 messages/s instead of one per touch event.
    _flush = Timer.periodic(const Duration(milliseconds: 16), (_) {
      final dx = _accX.truncate();
      final dy = _accY.truncate();
      if (dx != 0 || dy != 0) {
        _accX -= dx;
        _accY -= dy;
        link.fire('mouse.move', {'dx': dx, 'dy': dy});
      }
    });
  }

  @override
  void dispose() {
    _flush?.cancel();
    super.dispose();
  }

  void _click(String button, [int count = 1]) =>
      link.fire('mouse.click', {'button': button, 'count': count});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _click('left'),
              onDoubleTap: () => _click('left', 2),
              onLongPress: () => _click('right'),
              onScaleUpdate: (d) {
                if (d.pointerCount >= 2) {
                  // two fingers: scroll
                  _scrollAcc += d.focalPointDelta.dy / 12;
                  final steps = _scrollAcc.truncate();
                  if (steps != 0) {
                    _scrollAcc -= steps;
                    link.fire('mouse.scroll', {'dy': -steps});
                  }
                } else {
                  _accX += d.focalPointDelta.dx * _sensitivity;
                  _accY += d.focalPointDelta.dy * _sensitivity;
                }
              },
              child: Container(
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppTheme.border),
                ),
                child: const Center(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'Drag to move · tap to click\ndouble-tap to double-click · long-press to right-click\ntwo fingers to scroll',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.secondary, fontSize: 12),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _PadButton('Left', () => _click('left'))),
              const SizedBox(width: 8),
              Expanded(child: _PadButton('Double', () => _click('left', 2))),
              const SizedBox(width: 8),
              Expanded(child: _PadButton('Right', () => _click('right'))),
            ],
          ),
        ],
      ),
    );
  }
}

class _PadButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _PadButton(this.label, this.onTap);
  @override
  Widget build(BuildContext context) => FilledButton.tonal(
    onPressed: onTap,
    style: FilledButton.styleFrom(
      padding: const EdgeInsets.symmetric(vertical: 16),
    ),
    child: Text(label),
  );
}

// ---------------------------------------------------------------- keyboard
class _KeyboardTab extends StatefulWidget {
  const _KeyboardTab();
  @override
  State<_KeyboardTab> createState() => _KeyboardTabState();
}

class _KeyboardTabState extends State<_KeyboardTab> {
  final link = LaplinkWebSocketService.instance;
  final _controller = TextEditingController();
  String _previous = '';
  final Set<String> _mods = {};

  /// Live typing: send only what changed between the previous and current text.
  void _onChanged(String text) {
    int common = 0;
    while (common < _previous.length &&
        common < text.length &&
        _previous[common] == text[common]) {
      common++;
    }
    final deletions = _previous.length - common;
    for (var i = 0; i < deletions; i++) {
      link.fire('key.press', {'key': 'backspace'});
    }
    final added = text.substring(common);
    if (added.isNotEmpty) link.fire('key.text', {'text': added});
    _previous = text;
    if (text.length > 200) {
      _controller.clear();
      _previous = '';
    }
  }

  void _key(String key) {
    link.fire('key.press', {'key': key, 'modifiers': _mods.toList()});
    if (_mods.isNotEmpty) setState(_mods.clear);
  }

  void _combo(String key, List<String> mods) =>
      link.fire('key.press', {'key': key, 'modifiers': mods});

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget key(String label, String k) =>
        OutlinedButton(onPressed: () => _key(k), child: Text(label));
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        TextField(
          controller: _controller,
          onChanged: _onChanged,
          autocorrect: false,
          enableSuggestions: false,
          decoration: const InputDecoration(
            labelText: 'Type here – text goes to the laptop as you type',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            key('Enter', 'enter'),
            key('Esc', 'escape'),
            key('⌫', 'backspace'),
            key('Tab', 'tab'),
            key('Del', 'delete'),
            key('Space', 'space'),
            key('◀', 'left'),
            key('▲', 'up'),
            key('▼', 'down'),
            key('▶', 'right'),
            key('Home', 'home'),
            key('End', 'end'),
            key('PgUp', 'pageup'),
            key('PgDn', 'pagedown'),
            key('Win', 'win'),
            key('Menu', 'menu'),
            key('PrtSc', 'printscreen'),
          ],
        ),
        const SizedBox(height: 14),
        const Text(
          'Function keys',
          style: TextStyle(color: AppTheme.secondary, fontSize: 12),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [for (var i = 1; i <= 12; i++) key('F$i', 'f$i')],
        ),
        const SizedBox(height: 14),
        const Text(
          'Modifiers (apply to the next key)',
          style: TextStyle(color: AppTheme.secondary, fontSize: 12),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          children: [
            for (final m in const ['ctrl', 'alt', 'shift', 'win'])
              FilterChip(
                label: Text(m.toUpperCase()),
                selected: _mods.contains(m),
                onSelected: (v) =>
                    setState(() => v ? _mods.add(m) : _mods.remove(m)),
              ),
          ],
        ),
        const SizedBox(height: 14),
        const Text(
          'Shortcuts',
          style: TextStyle(color: AppTheme.secondary, fontSize: 12),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(
              onPressed: () => _combo('c', ['ctrl']),
              child: const Text('Copy'),
            ),
            OutlinedButton(
              onPressed: () => _combo('v', ['ctrl']),
              child: const Text('Paste'),
            ),
            OutlinedButton(
              onPressed: () => _combo('z', ['ctrl']),
              child: const Text('Undo'),
            ),
            OutlinedButton(
              onPressed: () => _combo('a', ['ctrl']),
              child: const Text('Select all'),
            ),
            OutlinedButton(
              onPressed: () => _combo('escape', ['ctrl', 'shift']),
              child: const Text('Task Manager'),
            ),
            OutlinedButton(
              onPressed: () => _combo('e', ['win']),
              child: const Text('File Explorer'),
            ),
            OutlinedButton(
              onPressed: () => _combo('tab', ['win']),
              child: const Text('Task view'),
            ),
            OutlinedButton(
              onPressed: () => _combo('f4', ['alt']),
              child: const Text('Close window'),
            ),
            OutlinedButton(
              onPressed: () => _combo('tab', ['alt']),
              child: const Text('Alt+Tab'),
            ),
            OutlinedButton(
              onPressed: () => _combo('d', ['win']),
              child: const Text('Show desktop'),
            ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- media
class _MediaTab extends StatelessWidget {
  const _MediaTab();

  @override
  Widget build(BuildContext context) {
    final link = LaplinkWebSocketService.instance;
    Widget big(
      IconData icon,
      String label,
      String action, [
      Map<String, dynamic> payload = const {},
    ]) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.filledTonal(
          iconSize: 34,
          padding: const EdgeInsets.all(16),
          onPressed: () => link
              .request('media.$action', payload)
              .catchError((_) => <String, dynamic>{}),
          icon: Icon(icon),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppTheme.secondary),
        ),
      ],
    );
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              big(Icons.skip_previous_rounded, 'Previous', 'previous'),
              big(Icons.play_arrow_rounded, 'Play / pause', 'play_pause'),
              big(Icons.skip_next_rounded, 'Next', 'next'),
            ],
          ),
          const SizedBox(height: 36),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              big(Icons.volume_down_rounded, 'Volume −', 'volume_down', {
                'steps': 2,
              }),
              big(Icons.volume_off_rounded, 'Mute', 'mute'),
              big(Icons.volume_up_rounded, 'Volume +', 'volume_up', {
                'steps': 2,
              }),
            ],
          ),
        ],
      ),
    );
  }
}
