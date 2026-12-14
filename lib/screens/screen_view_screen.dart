import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/protocol_utils.dart';
import '../services/laplink_storage_service.dart';
import '../services/laplink_websocket_service.dart';
import '../theme/app_theme.dart';

/// Live view of the Windows desktop. Frames arrive as binary JPEGs on the central socket.
class ScreenViewScreen extends StatefulWidget {
  const ScreenViewScreen({super.key});
  @override
  State<ScreenViewScreen> createState() => _ScreenViewScreenState();
}

class _ScreenViewScreenState extends State<ScreenViewScreen> {
  final link = LaplinkWebSocketService.instance;
  final _storage = LaplinkStorageService();
  StreamSubscription<Uint8List>? _sub;
  ScreenFrame? _frame;
  bool _streaming = false;
  String? _error;
  int _quality = 50;
  double _scale = 0.5;
  int _fps = 10;

  @override
  void initState() {
    super.initState();
    _sub = link.frames.listen((data) {
      final f = ScreenFrame.parse(data);
      if (f != null && mounted) setState(() => _frame = f);
    });
    link.addListener(_onLinkChanged);
    _init();
  }

  Future<void> _init() async {
    final p = await _storage.getScreenPrefs();
    _quality = p.quality;
    _scale = p.scale;
    _fps = p.fps;
    await _start();
  }

  void _onLinkChanged() {
    if (!mounted) return;
    if (link.isConnected && !_streaming) _start(); // resume after a reconnect
    if (!link.isConnected) _streaming = false;
    setState(() {});
  }

  Future<void> _start() async {
    if (!link.isConnected) return;
    try {
      await link.request('screen.start', {'fps': _fps, 'quality': _quality, 'scale': _scale});
      _streaming = true;
      if (mounted) setState(() => _error = null);
    } on LaplinkException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  void dispose() {
    link.removeListener(_onLinkChanged);
    _sub?.cancel();
    link.fire('screen.stop');
    super.dispose();
  }

  void _pointer(Offset local, Size box) {
    final f = _frame;
    if (f == null) return;
    final m = mapToImage(
        touchX: local.dx, touchY: local.dy, boxW: box.width, boxH: box.height, imgW: f.width, imgH: f.height);
    if (m != null) link.fire('mouse.move_abs', {'x': m.x, 'y': m.y});
  }

  void _settings() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.surface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Image quality: $_quality'),
            Slider(min: 20, max: 90, divisions: 14, value: _quality.toDouble(), onChanged: (v) => setSheet(() => _quality = v.round())),
            Text('Resolution: ${(_scale * 100).round()}%'),
            Slider(min: 0.3, max: 1.0, divisions: 7, value: _scale, onChanged: (v) => setSheet(() => _scale = v)),
            Text('Frame rate: $_fps fps (max 15)'),
            Slider(min: 2, max: 15, divisions: 13, value: _fps.toDouble(), onChanged: (v) => setSheet(() => _fps = v.round())),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await _storage.saveScreenPrefs(_quality, _scale, _fps);
                await _start();
              },
              child: const Text('Apply'),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = _frame;
    return Scaffold(
      appBar: AppBar(title: const Text('Desktop'), actions: [
        IconButton(onPressed: _settings, icon: const Icon(Icons.tune_rounded)),
      ]),
      backgroundColor: Colors.black,
      body: Stack(children: [
        if (f == null)
          Center(
            child: Text(_error ?? (link.isConnected ? 'Waiting for first frame…' : 'Not connected'),
                style: const TextStyle(color: AppTheme.secondary)),
          )
        else
          LayoutBuilder(builder: (context, c) {
            final size = Size(c.maxWidth, c.maxHeight);
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) {
                _pointer(d.localPosition, size);
                link.fire('mouse.click', {'button': 'left'});
              },
              onLongPressStart: (d) {
                _pointer(d.localPosition, size);
                link.fire('mouse.click', {'button': 'right'});
              },
              onPanUpdate: (d) => _pointer(d.localPosition, size),
              child: SizedBox.expand(child: Image.memory(f.jpeg, fit: BoxFit.contain, gaplessPlayback: true)),
            );
          }),
        if (!link.isConnected)
          Positioned(
            top: 0, left: 0, right: 0,
            child: Container(
              color: Colors.orange.withValues(alpha: 0.85),
              padding: const EdgeInsets.all(6),
              child: const Text('Connection lost – reconnecting…', textAlign: TextAlign.center, style: TextStyle(color: Colors.black)),
            ),
          ),
      ]),
    );
  }
}
