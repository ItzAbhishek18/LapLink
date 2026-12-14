import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/networking/connection_service.dart';
import '../../core/networking/protocol.dart';
import '../../shared/themes/app_theme.dart';
import '../../shared/widgets/common.dart';

/// Screen mirroring (view only) and remote desktop (view + pointer) are separate modes chosen when the session starts.
/// In view mode the laptop refuses absolute pointer commands, so a view-only session cannot accidentally control it.
class RemoteDesktopScreen extends StatefulWidget {
  const RemoteDesktopScreen({super.key});
  @override
  State<RemoteDesktopScreen> createState() => _RemoteDesktopScreenState();
}

class _RemoteDesktopScreenState extends State<RemoteDesktopScreen> {
  final link = ConnectionService.instance;
  StreamSubscription<ScreenFrame>? _sub;
  Uint8List? _jpeg;
  int _w = 16, _h = 9;
  bool _control = false, _paused = false, _full = false, _running = false;
  int _fps = 10, _quality = 50;
  double _scale = .5;
  int _frames = 0, _bytes = 0;
  double _fpsNow = 0, _kbps = 0;
  Timer? _meter;
  String? _err;

  @override
  void dispose() {
    _meter?.cancel();
    _sub?.cancel();
    if (_running && link.isConnected)
      link.call('screen', 'stop').then<void>((_) {}, onError: (Object _) {});
    link.keepAliveInBackground = false;
    if (_full) _setFull(false);
    super.dispose();
  }

  Future<void> _start() async {
    setState(() => _err = null);
    try {
      await link.call('screen', 'start', {
        'mode': _control ? 'control' : 'view',
        'fps': _fps,
        'quality': _quality,
        'scale': _scale,
      });
      link.keepAliveInBackground = true;
      _sub ??= link.frames.listen((f) {
        _frames++;
        _bytes += f.jpeg.length;
        if (!mounted) return;
        setState(() {
          _jpeg = Uint8List.fromList(f.jpeg);
          _w = f.width;
          _h = f.height;
        });
      });
      _meter ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() {
          _fpsNow = _frames.toDouble();
          _kbps = _bytes * 8 / 1000;
          _frames = 0;
          _bytes = 0;
        });
      });
      setState(() {
        _running = true;
        _paused = false;
      });
    } on LaplinkException catch (e) {
      setState(() => _err = e.message);
    }
  }

  Future<void> _stop() async {
    await run(context, 'screen', 'stop');
    link.keepAliveInBackground = false;
    if (mounted)
      setState(() {
        _running = false;
        _jpeg = null;
      });
  }

  Future<void> _apply() async {
    if (!_running) return;
    await run(context, 'screen', 'configure', {
      'fps': _fps,
      'quality': _quality,
      'scale': _scale,
    });
  }

  void _setFull(bool on) {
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

  // Normalised (0..1) position inside the displayed image, or null if the touch is outside it (letterbox bars).
  Offset? _norm(Offset local, Size box) {
    final ar = _w / _h;
    double dw = box.width, dh = box.width / ar;
    if (dh > box.height) {
      dh = box.height;
      dw = dh * ar;
    }
    final ox = (box.width - dw) / 2, oy = (box.height - dh) / 2;
    final x = (local.dx - ox) / dw, y = (local.dy - oy) / dh;
    return (x < 0 || x > 1 || y < 0 || y > 1) ? null : Offset(x, y);
  }

  void _point(Offset local, Size box) {
    final n = _norm(local, box);
    if (n != null) link.fire('mouse', 'move_abs', {'x': n.dx, 'y': n.dy});
  }

  String get _quality_ => _kbps <= 0
      ? '—'
      : (_fpsNow >= _fps * .8
            ? 'Good'
            : (_fpsNow >= _fps * .4 ? 'Fair' : 'Poor'));

  void _settings() => showModalBottomSheet<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Stream quality',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final p in const [
                    ('Low', 6, 35, .35),
                    ('Balanced', 10, 50, .5),
                    ('High', 15, 70, .75),
                  ])
                    ActionChip(
                      label: Text(p.$1),
                      onPressed: () {
                        set(() {
                          _fps = p.$2;
                          _quality = p.$3;
                          _scale = p.$4;
                        });
                        setState(() {});
                        _apply();
                      },
                    ),
                ],
              ),
              Row(
                children: [
                  const SizedBox(width: 90, child: Text('Frame rate')),
                  Expanded(
                    child: Slider(
                      value: _fps.toDouble(),
                      min: 1,
                      max: 15,
                      divisions: 14,
                      label: '$_fps fps',
                      onChanged: (v) {
                        set(() => _fps = v.round());
                        setState(() {});
                      },
                      onChangeEnd: (_) => _apply(),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  const SizedBox(width: 90, child: Text('Resolution')),
                  Expanded(
                    child: Slider(
                      value: _scale,
                      min: .25,
                      max: 1,
                      divisions: 3,
                      label: '${(_scale * 100).round()}%',
                      onChanged: (v) {
                        set(() => _scale = v);
                        setState(() {});
                      },
                      onChangeEnd: (_) => _apply(),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  const SizedBox(width: 90, child: Text('Image quality')),
                  Expanded(
                    child: Slider(
                      value: _quality.toDouble(),
                      min: 10,
                      max: 95,
                      onChanged: (v) {
                        set(() => _quality = v.round());
                        setState(() {});
                      },
                      onChangeEnd: (_) => _apply(),
                    ),
                  ),
                ],
              ),
              const Text(
                'Lower settings use less Wi-Fi bandwidth. Frames are JPEG images (not video), so very high settings can saturate Wi-Fi.',
                style: TextStyle(fontSize: 11, color: AppTheme.secondary),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  void _keys() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      final c = TextEditingController();
      return Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          MediaQuery.of(ctx).viewInsets.bottom + 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: c,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'Type to the laptop',
                suffixIcon: IconButton(
                  icon: const Icon(Icons.send_rounded),
                  onPressed: () {
                    if (c.text.isNotEmpty)
                      link.fire('keyboard', 'text', {'text': c.text});
                    c.clear();
                  },
                ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final k in const [
                  'enter',
                  'backspace',
                  'escape',
                  'tab',
                  'delete',
                  'left',
                  'right',
                  'up',
                  'down',
                ])
                  OutlinedButton(
                    onPressed: () => link.fire('keyboard', 'press', {'key': k}),
                    child: Text(k),
                  ),
              ],
            ),
          ],
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: _full
        ? null
        : AppBar(
            title: const Text('Remote screen'),
            actions: [
              if (_running)
                IconButton(
                  tooltip: 'Quality',
                  icon: const Icon(Icons.tune_rounded),
                  onPressed: _settings,
                ),
            ],
          ),
    body: NeedsConnection(
      child: !_running
          ? ListView(
              padding: const EdgeInsets.all(16),
              children: [
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Mode',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(
                            value: false,
                            icon: Icon(Icons.visibility_outlined),
                            label: Text('View only'),
                          ),
                          ButtonSegment(
                            value: true,
                            icon: Icon(Icons.touch_app_outlined),
                            label: Text('Control'),
                          ),
                        ],
                        selected: {_control},
                        onSelectionChanged: (s) =>
                            setState(() => _control = s.first),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _control
                            ? 'You can move the pointer and click by touching the screen, and send keys.'
                            : 'Mirror only. The laptop ignores pointer commands in this mode.',
                        style: const TextStyle(
                          color: AppTheme.secondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _start,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Start'),
                  ),
                ),
                if (_err != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _err!,
                      style: const TextStyle(color: AppTheme.danger),
                    ),
                  ),
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(
                    'Streams the primary display as JPEG frames over your encrypted connection. Quality adapts with the settings (tune icon).',
                    style: TextStyle(color: AppTheme.secondary, fontSize: 11),
                  ),
                ),
              ],
            )
          : Column(
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final size = Size(box.maxWidth, box.maxHeight);
                      final img = _jpeg == null
                          ? const Center(child: CircularProgressIndicator())
                          : Image.memory(
                              _jpeg!,
                              fit: BoxFit.contain,
                              gaplessPlayback: true,
                            );
                      if (!_control)
                        return Container(color: Colors.black, child: img);
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapUp: (d) {
                          _point(d.localPosition, size);
                          link.fire('mouse', 'click', {'button': 'left'});
                        },
                        onDoubleTapDown: (d) => _point(d.localPosition, size),
                        onLongPressStart: (d) {
                          _point(d.localPosition, size);
                          link.fire('mouse', 'click', {'button': 'right'});
                        },
                        onPanStart: (d) {
                          _point(d.localPosition, size);
                          link.fire('mouse', 'button', {
                            'button': 'left',
                            'state': 'down',
                          });
                        },
                        onPanUpdate: (d) => _point(d.localPosition, size),
                        onPanEnd: (_) => link.fire('mouse', 'button', {
                          'button': 'left',
                          'state': 'up',
                        }),
                        child: Container(color: Colors.black, child: img),
                      );
                    },
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Container(
                    color: AppTheme.surface,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.circle,
                          size: 10,
                          color: _quality_ == 'Good'
                              ? AppTheme.success
                              : (_quality_ == 'Fair'
                                    ? AppTheme.warning
                                    : AppTheme.danger),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${_fpsNow.round()} fps · ${_kbps.round()} kbit/s · $_quality_  ·  ${_control ? 'control' : 'view'}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppTheme.secondary,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: _paused ? 'Resume' : 'Pause',
                          icon: Icon(
                            _paused
                                ? Icons.play_arrow_rounded
                                : Icons.pause_rounded,
                          ),
                          onPressed: () async {
                            await run(
                              context,
                              'screen',
                              _paused ? 'resume' : 'pause',
                            );
                            setState(() => _paused = !_paused);
                          },
                        ),
                        if (_control)
                          IconButton(
                            tooltip: 'Keyboard',
                            icon: const Icon(Icons.keyboard_rounded),
                            onPressed: _keys,
                          ),
                        IconButton(
                          tooltip: 'Fullscreen',
                          icon: Icon(
                            _full
                                ? Icons.fullscreen_exit_rounded
                                : Icons.fullscreen_rounded,
                          ),
                          onPressed: () => _setFull(!_full),
                        ),
                        IconButton(
                          tooltip: 'Stop',
                          icon: const Icon(
                            Icons.stop_rounded,
                            color: AppTheme.danger,
                          ),
                          onPressed: _stop,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    ),
  );
}
