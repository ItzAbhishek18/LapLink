import 'package:flutter/material.dart';

import '../wigets/confirm_dialog.dart';
import 'laplink_websocket_service.dart';

/// Power actions with explicit confirmation for the destructive ones.
Future<void> runPowerAction(BuildContext context, String action) async {
  final link = LaplinkWebSocketService.instance;
  const confirmText = {
    'sleep': ('Put the laptop to sleep?', 'Sleep'),
    'shutdown': ('Shut down the laptop?', 'Shut down'),
    'restart': ('Restart the laptop?', 'Restart'),
  };
  final bool needsConfirm = confirmText.containsKey(action);
  if (needsConfirm) {
    final (title, label) = confirmText[action]!;
    final ok = await confirmAction(
      context,
      title: title,
      message: action == 'sleep'
          ? 'You will lose the connection until the laptop wakes up.'
          : 'Unsaved work on the laptop may be lost. You get 10 seconds to cancel afterwards.',
      confirmLabel: label,
    );
    if (!ok || !context.mounted) return;
  }
  try {
    await link.request('power.$action', needsConfirm ? {'confirm': true} : {});
    if (!context.mounted) return;
    if (action == 'shutdown' || action == 'restart') {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(action == 'shutdown' ? 'Shutting down in 10 s' : 'Restarting in 10 s'),
          duration: const Duration(seconds: 9),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: 'CANCEL',
            onPressed: () => link.request('power.cancel').catchError((_) => <String, dynamic>{}),
          ),
        ));
    } else {
      showMessage(context, action == 'lock' ? 'Laptop locked' : 'Done');
    }
  } on LaplinkException catch (e) {
    if (context.mounted) showMessage(context, e.message);
  }
}
