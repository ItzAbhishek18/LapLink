import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/networking/connection_service.dart';
import '../../core/services/prefs.dart';
import '../../shared/themes/app_theme.dart';
import '../../shared/widgets/common.dart';
import 'touchpad_engine.dart';

class TouchpadScreen extends StatefulWidget {
  const TouchpadScreen({super.key});
  @override
  State<TouchpadScreen> createState() => _TouchpadScreenState();
}

class _TouchpadScreenState extends State<TouchpadScreen> {
  final link = ConnectionService.instance;
  final engine = TouchpadEngine();
  bool _full = false;

  void _apply(List<PadAction> actions) {
    for (final a in actions) {
      switch (a) {
        case PadMove(:final dx, :final dy):
          link.fire('mouse', 'move', {'dx': dx, 'dy': dy});
        case PadClick(:final button):
          link.fire('mouse', 'click', {'button': button});
        case PadScroll(:final dx, :final dy):
          link.fire('mouse', 'scroll', {
            'dx': dx.clamp(-50, 50),
            'dy': dy.clamp(-50, 50),
          });
        case PadZoom(:final delta):
          link.fire('mouse', 'zoom', {'delta': delta.clamp(-20, 20)});
        case PadDrag(:final down):
          link.fire('mouse', 'button', {
            'button': 'left',
            'state': down ? 'down' : 'up',
          });
          if (down) HapticFeedback.selectionClick();
      }
    }
  }

  void _fullscreen(bool on) {
    setState(() => _full = on);
    SystemChrome.setEnabledSystemUIMode(
      on ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
    SystemChrome.setPreferredOrientations(
      on
          ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
          : DeviceOrientation.values,
    );
  }

  @override
  void dispose() {
    if (_full) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Prefs.instance;
    engine
      ..sensitivity = p.sensitivity
      ..naturalScroll = p.naturalScroll
      ..tapToClick = p.tapToClick;
    Widget btn(String label, String b) => Expanded(
      child: SizedBox(
        height: 54,
        child: FilledButton.tonal(
          onPressed: () => link.fire('mouse', 'click', {'button': b}),
          child: Text(label),
        ),
      ),
    );
    final pad = Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) => _apply(
        engine.down(
          e.pointer,
          e.localPosition.dx,
          e.localPosition.dy,
          e.timeStamp.inMilliseconds,
        ),
      ),
      onPointerMove: (e) => _apply(
        engine.move(
          e.pointer,
          e.localPosition.dx,
          e.localPosition.dy,
          e.timeStamp.inMilliseconds,
        ),
      ),
      onPointerUp: (e) => _apply(
        engine.up(
          e.pointer,
          e.localPosition.dx,
          e.localPosition.dy,
          e.timeStamp.inMilliseconds,
        ),
      ),
      onPointerCancel: (e) => _apply(
        engine.up(
          e.pointer,
          e.localPosition.dx,
          e.localPosition.dy,
          e.timeStamp.inMilliseconds,
        ),
      ),
      child: Container(
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppTheme.border),
        ),
        child: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Move: one finger   ·   Click: tap   ·   Drag: tap, then touch and move\nScroll: two fingers   ·   Right-click: two-finger tap   ·   Zoom: pinch',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppTheme.secondary,
                fontSize: 12,
                height: 1.6,
              ),
            ),
          ),
        ),
      ),
    );
    return Scaffold(
      appBar: _full
          ? null
          : AppBar(
              title: const Text('Touchpad'),
              actions: [
                IconButton(
                  tooltip: 'Fullscreen',
                  icon: const Icon(Icons.fullscreen_rounded),
                  onPressed: () => _fullscreen(true),
                ),
              ],
            ),
      body: NeedsConnection(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Expanded(
                  child: Stack(
                    children: [
                      Positioned.fill(child: pad),
                      if (_full)
                        Positioned(
                          top: 6,
                          right: 6,
                          child: IconButton(
                            icon: const Icon(Icons.fullscreen_exit_rounded),
                            onPressed: () => _fullscreen(false),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    btn('Left', 'left'),
                    const SizedBox(width: 8),
                    btn('Middle', 'middle'),
                    const SizedBox(width: 8),
                    btn('Right', 'right'),
                  ],
                ),
                Row(
                  children: [
                    const Text(
                      'Speed',
                      style: TextStyle(color: AppTheme.secondary, fontSize: 12),
                    ),
                    Expanded(
                      child: Slider(
                        value: p.sensitivity,
                        min: .5,
                        max: 4,
                        onChanged: (v) => p.update(sens: v),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
