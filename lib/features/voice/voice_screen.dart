import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../core/networking/connection_service.dart';
import '../../core/services/prefs.dart';
import '../../shared/themes/app_theme.dart';
import '../../shared/widgets/common.dart';
import '../monitoring/monitor_screen.dart';
import 'voice_parser.dart';

/// Predefined voice commands using the phone's speech recogniser (microphone permission is requested on first use).
/// Disruptive commands are always confirmed. Nothing is sent to LAPLINK servers; there are none.
class VoiceScreen extends StatefulWidget {
  const VoiceScreen({super.key});
  @override
  State<VoiceScreen> createState() => _VoiceScreenState();
}

class _VoiceScreenState extends State<VoiceScreen> {
  final link = ConnectionService.instance;
  final _stt = SpeechToText();
  final _typed = TextEditingController();
  bool _ready = false, _listening = false;
  String _heard = '', _status = '';

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _stt.cancel();
    _typed.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final ok = await _stt.initialize(
      onStatus: (s) {
        if (mounted && (s == 'done' || s == 'notListening'))
          setState(() => _listening = false);
      },
      onError: (e) {
        if (mounted)
          setState(() {
            _listening = false;
            _status = 'Speech error: ${e.errorMsg}';
          });
      },
    );
    if (mounted)
      setState(() {
        _ready = ok;
        if (!ok) _status = 'Speech recognition is unavailable or the microphone permission was denied. You can type a command instead.';
      });
  }

  Future<void> _listen() async {
    if (!_ready) return _init();
    setState(() {
      _heard = '';
      _status = '';
      _listening = true;
    });
    await _stt.listen(
      localeId: Prefs.instance.voiceLocale.isEmpty
          ? null
          : Prefs.instance.voiceLocale,
      listenFor: const Duration(seconds: 8),
      pauseFor: const Duration(seconds: 2),
      onResult: (r) {
        setState(() => _heard = r.recognizedWords);
        if (r.finalResult) _handle(r.recognizedWords);
      },
    );
  }

  Future<void> _handle(String text) async {
    final intent = parseVoice(text);
    if (intent == null)
      return setState(
        () => _status = 'Sorry, I do not know that command. Try "open Chrome", "mute", "volume up", "lock my laptop".',
      );
    setState(() => _status = intent.feedback);
    if (intent.needsConfirmation || Prefs.instance.voiceConfirmAll) {
      if (!await confirmAction(
        context,
        title: intent.feedback,
        message: 'Heard: "$text"',
        confirmLabel: 'Do it',
        danger: intent.needsConfirmation && intent.kind != VoiceKind.lock,
      ))
        return setState(() => _status = 'Cancelled');
    }
    if (!mounted) return;
    switch (intent.kind) {
      case VoiceKind.launchApp:
        final r = await run(context, 'apps', 'list');
        if (r == null || !mounted) return;
        final apps = ((r['apps'] as List?) ?? const [])
            .map(
              (e) =>
                  (id: (e as Map)['id'] as String, name: e['name'] as String),
            )
            .toList();
        final id = matchAppId(intent.appName!, apps);
        if (id == null)
          return setState(
            () => _status = 'No installed app matches "${intent.appName}".',
          );
        await run(context, 'apps', 'launch', {
          'id': id,
        }, 'Opening ${intent.appName}');
      case VoiceKind.media:
        await run(context, 'media', intent.mediaAction!);
      case VoiceKind.volume:
        await run(context, 'media', intent.up ? 'volume_up' : 'volume_down', {
          'steps': 3,
        });
      case VoiceKind.lock:
        await run(context, 'power', 'lock');
      case VoiceKind.sleep:
        await run(context, 'power', 'sleep', {'confirm': true});
      case VoiceKind.shutdown:
        await run(context, 'power', 'shutdown', {
          'confirm': true,
        }, 'Shutting down in 10 seconds');
      case VoiceKind.restart:
        await run(context, 'power', 'restart', {
          'confirm': true,
        }, 'Restarting in 10 seconds');
      case VoiceKind.showMonitoring:
        Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => const MonitorScreen()),
        );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Voice')),
    body: NeedsConnection(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: Column(
              children: [
                IconButton.filled(
                  iconSize: 48,
                  style: IconButton.styleFrom(
                    backgroundColor: _listening
                        ? AppTheme.danger
                        : AppTheme.primary,
                    padding: const EdgeInsets.all(24),
                  ),
                  onPressed: _listening ? null : _listen,
                  icon: Icon(
                    _listening ? Icons.hearing_rounded : Icons.mic_rounded,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  _listening ? 'Listening…' : 'Tap and speak',
                  style: const TextStyle(color: AppTheme.secondary),
                ),
              ],
            ),
          ),
          if (_heard.isNotEmpty)
            AppCard(
              child: Text('“$_heard”', style: const TextStyle(fontSize: 16)),
            ),
          if (_status.isNotEmpty)
            Text(_status, style: const TextStyle(color: AppTheme.secondary)),
          const SectionLabel('Or type a command'),
          TextField(
            controller: _typed,
            decoration: InputDecoration(
              hintText: 'e.g. open Chrome',
              suffixIcon: IconButton(
                icon: const Icon(Icons.send_rounded),
                onPressed: () {
                  setState(() => _heard = _typed.text);
                  _handle(_typed.text);
                },
              ),
            ),
            onSubmitted: (v) {
              setState(() => _heard = v);
              _handle(v);
            },
          ),
          const SectionLabel('Voice settings'),
          AppCard(
            child: Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Confirm every command'),
                  subtitle: const Text(
                    'Disruptive ones (lock, sleep, shut down, restart) are always confirmed',
                    style: TextStyle(fontSize: 11),
                  ),
                  value: Prefs.instance.voiceConfirmAll,
                  onChanged: (v) =>
                      setState(() => Prefs.instance.update(voiceConfirmAll: v)),
                ),
                TextFormField(
                  initialValue: Prefs.instance.voiceLocale,
                  decoration: const InputDecoration(
                    labelText: 'Language code (e.g. en_US, en_GB; empty = phone default)',
                    isDense: true,
                  ),
                  onChanged: (v) =>
                      Prefs.instance.update(voiceLocale: v.trim()),
                ),
              ],
            ),
          ),
          const SectionLabel('Commands'),
          const Text(
            '“Open Chrome” · “Launch Spotify” · “Mute my laptop” · “Increase volume” · “Next song” · “Pause” · “Lock my laptop” · “Show laptop performance” · “Shut down” · “Restart”',
            style: TextStyle(
              color: AppTheme.secondary,
              fontSize: 12,
              height: 1.6,
            ),
          ),
        ],
      ),
    ),
  );
}
