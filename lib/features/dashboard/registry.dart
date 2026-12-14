import 'package:flutter/material.dart';

import '../../core/networking/connection_service.dart';
import '../../shared/widgets/common.dart';
import '../applications/apps_screen.dart';
import '../assistant/assistant_screen.dart';
import '../automation/automation_screen.dart';
import '../clipboard/clipboard_screen.dart';
import '../files/files_screen.dart';
import '../keyboard/keyboard_screen.dart';
import '../media/media_screen.dart';
import '../notifications/notifications_screen.dart';
import '../power/power_screen.dart';
import '../remote_desktop/remote_desktop_screen.dart';
import '../touchpad/touchpad_screen.dart';
import '../voice/voice_screen.dart';

/// One list drives the Controls tab and the "recently used" chips.
class ControlEntry {
  final String id, title, subtitle;
  final IconData icon;
  final Widget Function() builder;
  const ControlEntry(
    this.id,
    this.title,
    this.subtitle,
    this.icon,
    this.builder,
  );
}

final List<ControlEntry> kControls = [
  ControlEntry(
    'touchpad',
    'Touchpad',
    'Mouse & gestures',
    Icons.mouse_outlined,
    () => const TouchpadScreen(),
  ),
  ControlEntry(
    'keyboard',
    'Keyboard',
    'Keys & shortcuts',
    Icons.keyboard_outlined,
    () => const KeyboardScreen(),
  ),
  ControlEntry(
    'media',
    'Media',
    'Playback & volume',
    Icons.music_note_outlined,
    () => const MediaScreen(),
  ),
  ControlEntry(
    'desktop',
    'Remote screen',
    'View or control',
    Icons.desktop_windows_outlined,
    () => const RemoteDesktopScreen(),
  ),
  ControlEntry(
    'files',
    'Files',
    'Browse & transfer',
    Icons.folder_outlined,
    () => const FilesScreen(),
  ),
  ControlEntry(
    'clipboard',
    'Clipboard',
    'Copy between devices',
    Icons.content_paste_outlined,
    () => const ClipboardScreen(),
  ),
  ControlEntry(
    'apps',
    'Applications',
    'Launch software',
    Icons.apps_outlined,
    () => const AppsScreen(),
  ),
  ControlEntry(
    'power',
    'Power',
    'Lock, sleep, schedule',
    Icons.power_settings_new_rounded,
    () => const PowerScreen(),
  ),
  ControlEntry(
    'automation',
    'Automation',
    'Modes & quick actions',
    Icons.bolt_outlined,
    () => const AutomationScreen(),
  ),
  ControlEntry(
    'voice',
    'Voice',
    'Speak a command',
    Icons.mic_none_rounded,
    () => const VoiceScreen(),
  ),
  ControlEntry(
    'assistant',
    'Assistant',
    'Explain my laptop',
    Icons.psychology_alt_outlined,
    () => const AssistantScreen(),
  ),
  ControlEntry(
    'notifications',
    'Notifications',
    'Alerts & history',
    Icons.notifications_none_rounded,
    () => const NotificationsScreen(),
  ),
];

ControlEntry? controlById(String id) {
  for (final e in kControls) {
    if (e.id == id) return e;
  }
  return null;
}

final ValueNotifier<List<String>> recentControls = ValueNotifier<List<String>>(
  [],
);

void openControl(BuildContext context, ControlEntry e) {
  if (!ConnectionService.instance.isConnected && e.id != 'notifications') {
    showMsg(context, 'Not connected to the laptop yet.');
    return;
  }
  recentControls.value = [
    e.id,
    ...recentControls.value.where((x) => x != e.id),
  ].take(4).toList();
  Navigator.push(context, MaterialPageRoute<void>(builder: (_) => e.builder()));
}
