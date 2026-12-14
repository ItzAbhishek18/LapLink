/// Predefined voice commands (no cloud AI). Text comes from the phone's speech recogniser.
enum VoiceKind {
  launchApp,
  media,
  volume,
  lock,
  sleep,
  shutdown,
  restart,
  showMonitoring,
}

class VoiceIntent {
  final VoiceKind kind;
  final String? appName;
  final String? mediaAction; // play_pause | next | previous | mute
  final bool up;
  const VoiceIntent(
    this.kind, {
    this.appName,
    this.mediaAction,
    this.up = true,
  });

  /// Disruptive commands are always confirmed before they run.
  bool get needsConfirmation =>
      kind == VoiceKind.lock ||
      kind == VoiceKind.sleep ||
      kind == VoiceKind.shutdown ||
      kind == VoiceKind.restart;

  String get feedback {
    switch (kind) {
      case VoiceKind.launchApp:
        return 'Opening $appName';
      case VoiceKind.media:
        return const {
              'play_pause': 'Play / pause',
              'next': 'Next track',
              'previous': 'Previous track',
              'mute': 'Toggling mute',
            }[mediaAction] ??
            'Media';
      case VoiceKind.volume:
        return up ? 'Volume up' : 'Volume down';
      case VoiceKind.lock:
        return 'Lock the laptop';
      case VoiceKind.sleep:
        return 'Put the laptop to sleep';
      case VoiceKind.shutdown:
        return 'Shut the laptop down';
      case VoiceKind.restart:
        return 'Restart the laptop';
      case VoiceKind.showMonitoring:
        return 'Showing laptop performance';
    }
  }
}

VoiceIntent? parseVoice(String raw) {
  final t = raw
      .toLowerCase()
      .replaceAll(RegExp(r"[^a-z0-9 ]"), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (t.isEmpty) return null;
  final launch = RegExp(
    r'^(?:please )?(?:open|launch|start|run) (?:the )?(?:app )?(.+?)(?: (?:on|for) (?:my )?(?:laptop|computer|pc))?$',
  ).firstMatch(t);
  if (launch != null) {
    final n = launch
        .group(1)!
        .trim()
        .replaceFirst(RegExp(r' (?:app|application|program)$'), '');
    if (n.isNotEmpty && n != 'laptop')
      return VoiceIntent(VoiceKind.launchApp, appName: n);
  }
  bool has(String p) => RegExp('\\b($p)\\b').hasMatch(t);
  if (has('shut down|shutdown|turn off'))
    return const VoiceIntent(VoiceKind.shutdown);
  if (has('restart|reboot')) return const VoiceIntent(VoiceKind.restart);
  if (has('sleep|suspend')) return const VoiceIntent(VoiceKind.sleep);
  if (has('lock')) return const VoiceIntent(VoiceKind.lock);
  if (has('mute|unmute'))
    return const VoiceIntent(VoiceKind.media, mediaAction: 'mute');
  if (has('increase|raise|louder|turn up|volume up'))
    return const VoiceIntent(VoiceKind.volume, up: true);
  if (has('decrease|lower|quieter|turn down|volume down'))
    return const VoiceIntent(VoiceKind.volume, up: false);
  if (has('next') && has('track|song|music'))
    return const VoiceIntent(VoiceKind.media, mediaAction: 'next');
  if (has('previous|last') && has('track|song|music'))
    return const VoiceIntent(VoiceKind.media, mediaAction: 'previous');
  if (has('pause|play|resume'))
    return const VoiceIntent(VoiceKind.media, mediaAction: 'play_pause');
  if (has('performance|monitoring|system stats|cpu|resource'))
    return const VoiceIntent(VoiceKind.showMonitoring);
  return null;
}

/// Best match of a spoken name against installed app names (exact > starts-with > contains > all words).
String? matchAppId(String spoken, List<({String id, String name})> apps) {
  final s = spoken.toLowerCase().trim();
  if (s.isEmpty) return null;
  for (final test in <bool Function(String)>[
    (n) => n == s,
    (n) => n.startsWith(s),
    (n) => n.contains(s),
    (n) => s.split(' ').every(n.contains),
  ]) {
    for (final a in apps) {
      if (test(a.name.toLowerCase())) return a.id;
    }
  }
  return null;
}
