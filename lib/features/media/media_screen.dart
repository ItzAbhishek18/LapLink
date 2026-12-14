import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/models/entities.dart';
import '../../core/networking/connection_service.dart';
import '../../shared/themes/app_theme.dart';
import '../../shared/widgets/common.dart';

class MediaScreen extends StatefulWidget {
  const MediaScreen({super.key});
  @override
  State<MediaScreen> createState() => _MediaScreenState();
}

class _MediaScreenState extends State<MediaScreen> {
  final link = ConnectionService.instance;
  NowPlaying? _np;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _poll();
    _t = Timer.periodic(const Duration(seconds: 3), (_) => _poll());
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    if (!link.isConnected) return;
    try {
      final r = await link.call('media', 'now_playing');
      if (mounted) setState(() => _np = NowPlaying.fromJson(r));
    } catch (_) {}
  }

  Future<void> _do(String a, [Map<String, dynamic> p = const {}]) async {
    await run(context, 'media', a, p);
    Future<void>.delayed(const Duration(milliseconds: 500), _poll);
  }

  Widget _b(
    IconData i,
    String a, {
    double size = 34,
    Map<String, dynamic> p = const {},
  }) => IconButton.filledTonal(
    iconSize: size,
    onPressed: () => _do(a, p),
    icon: Icon(i),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Media')),
    body: NeedsConnection(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AppCard(
            child: Column(
              children: [
                const Icon(
                  Icons.music_note_rounded,
                  size: 40,
                  color: AppTheme.primary,
                ),
                const SizedBox(height: 8),
                if (_np == null)
                  const Text(
                    'Checking…',
                    style: TextStyle(color: AppTheme.secondary),
                  )
                else if (!_np!.available)
                  const Text(
                    'Track information is not available.\nThe controls below still work with any player.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppTheme.secondary, fontSize: 12),
                  )
                else ...[
                  Text(
                    _np!.title ?? 'Unknown title',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (_np!.artist != null)
                    Text(
                      _np!.artist!,
                      style: const TextStyle(color: AppTheme.secondary),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    _np!.playing ? 'Playing' : 'Paused',
                    style: TextStyle(
                      color: _np!.playing
                          ? AppTheme.success
                          : AppTheme.secondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _b(Icons.skip_previous_rounded, 'previous'),
              _b(Icons.play_arrow_rounded, 'play_pause', size: 46),
              _b(Icons.skip_next_rounded, 'next'),
            ],
          ),
          const SectionLabel('Volume'),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _b(
                Icons.volume_down_rounded,
                'volume_down',
                p: const {'steps': 2},
              ),
              _b(Icons.volume_off_rounded, 'mute'),
              _b(Icons.volume_up_rounded, 'volume_up', p: const {'steps': 2}),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Works with Spotify, YouTube in a browser, VLC and other players that respond to the Windows media keys.',
            style: TextStyle(color: AppTheme.secondary, fontSize: 11),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  );
}
