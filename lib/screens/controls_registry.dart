import 'package:flutter/material.dart';

import '../services/laplink_websocket_service.dart';
import '../services/recent_actions.dart';
import '../wigets/confirm_dialog.dart';
import 'files_screen.dart';
import 'remote_control_screen.dart';
import 'screen_view_screen.dart';

/// One entry of the Controls section. A single list feeds the Controls tab and the
/// "Recently used" chips on the Overview tab.
class ControlEntry {
  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final Widget Function() builder;
  const ControlEntry(this.id, this.title, this.subtitle, this.icon, this.builder);
}

final List<ControlEntry> kControls = [
  ControlEntry('touchpad', 'Touchpad', 'Mouse control', Icons.mouse_outlined,
      () => const RemoteControlScreen(initialTab: 0)),
  ControlEntry('keyboard', 'Keyboard', 'Type remotely', Icons.keyboard_outlined,
      () => const RemoteControlScreen(initialTab: 1)),
  ControlEntry('media', 'Media', 'Volume and playback', Icons.volume_up_outlined,
      () => const RemoteControlScreen(initialTab: 2)),
  ControlEntry('desktop', 'Desktop', 'View and touch', Icons.desktop_windows_outlined,
      () => const ScreenViewScreen()),
  ControlEntry('files', 'Files', 'Browse and download', Icons.folder_outlined,
      () => const FilesScreen()),
];

ControlEntry? controlById(String id) {
  for (final e in kControls) {
    if (e.id == id) return e;
  }
  return null;
}

/// Opens a control (only while connected) and records it as recently used.
void openControl(BuildContext context, ControlEntry entry) {
  if (!LaplinkWebSocketService.instance.isConnected) {
    showMessage(context, 'Not connected to the laptop yet.');
    return;
  }
  RecentActions.instance.use(entry.id);
  Navigator.push(context, MaterialPageRoute<void>(builder: (_) => entry.builder()));
}
