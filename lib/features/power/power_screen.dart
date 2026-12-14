import 'package:flutter/material.dart';

import '../../core/networking/connection_service.dart';
import '../../core/networking/discovery.dart';
import '../../shared/themes/app_theme.dart';
import '../../shared/widgets/common.dart';

class PowerScreen extends StatelessWidget {
  const PowerScreen({super.key});

  Future<void> _go(
    BuildContext c,
    String a,
    String title,
    String msg, {
    Map<String, dynamic> extra = const {},
    String? done,
  }) async {
    if (!await confirmAction(
      c,
      title: title,
      message: msg,
      confirmLabel: 'Yes, do it',
    ))
      return;
    if (c.mounted)
      await run(c, 'power', a, {
        'confirm': true,
        ...extra,
      }, done ?? 'Command sent');
  }

  Future<void> _schedule(BuildContext c) async {
    final mins = await showDialog<int>(
      context: c,
      builder: (ctx) => SimpleDialog(
        title: const Text('Shut down in…'),
        children: [
          for (final m in const [15, 30, 60, 120, 240])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, m),
              child: Text(
                m < 60 ? '$m minutes' : '${m ~/ 60} hour${m == 60 ? '' : 's'}',
              ),
            ),
        ],
      ),
    );
    if (mins != null && c.mounted)
      await _go(
        c,
        'schedule_shutdown',
        'Schedule shutdown?',
        'The laptop will shut down in $mins minutes. You can cancel it from this screen.',
        extra: {'seconds': mins * 60},
        done: 'Shutdown scheduled',
      );
  }

  Future<void> _wake(BuildContext c) async {
    final macs = ConnectionService.instance.profile?.macs ?? const [];
    if (macs.isEmpty)
      return showMsg(
        c,
        'No network address known yet. Connect to the laptop once while it is on.',
      );
    var ok = false;
    for (final m in macs) {
      ok = await sendWakeOnLan(m) || ok;
    }
    if (c.mounted)
      showMsg(
        c,
        ok
            ? 'Wake-up signal sent to ${macs.length} adapter(s). It only works on the same network and if Wake-on-LAN is enabled on the laptop.'
            : 'Could not send the wake-up signal.',
      );
  }

  @override
  Widget build(BuildContext context) {
    Widget tile(
      IconData i,
      String t,
      String s,
      VoidCallback f, {
      bool danger = false,
    }) => AppCard(
      onTap: f,
      child: Row(
        children: [
          Icon(i, color: danger ? AppTheme.danger : AppTheme.primary),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t, style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(
                  s,
                  style: const TextStyle(
                    color: AppTheme.secondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Power')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          NeedsConnection(
            child: Column(
              children: [
                tile(
                  Icons.lock_outline_rounded,
                  'Lock',
                  'Locks Windows. You unlock it on the laptop.',
                  () => run(context, 'power', 'lock', {}, 'Laptop locked'),
                ),
                tile(
                  Icons.bedtime_outlined,
                  'Sleep',
                  'The connection drops until the laptop wakes.',
                  () => _go(
                    context,
                    'sleep',
                    'Put the laptop to sleep?',
                    'You will lose the connection until it wakes up.',
                  ),
                ),
                tile(
                  Icons.restart_alt_rounded,
                  'Restart',
                  'Restarts in 10 seconds.',
                  () => _go(
                    context,
                    'restart',
                    'Restart the laptop?',
                    'Unsaved work may be lost. It restarts in 10 seconds; you can cancel below.',
                  ),
                  danger: true,
                ),
                tile(
                  Icons.power_settings_new_rounded,
                  'Shut down',
                  'Shuts down in 10 seconds.',
                  () => _go(
                    context,
                    'shutdown',
                    'Shut down the laptop?',
                    'Unsaved work may be lost. It shuts down in 10 seconds; you can cancel below.',
                  ),
                  danger: true,
                ),
                tile(
                  Icons.timer_outlined,
                  'Schedule shutdown',
                  'Choose a delay.',
                  () => _schedule(context),
                ),
                tile(
                  Icons.cancel_outlined,
                  'Cancel scheduled shutdown / restart',
                  'Stops a pending shutdown or restart.',
                  () => run(
                    context,
                    'power',
                    'cancel',
                    {},
                    'Cancelled (if one was pending)',
                  ),
                ),
              ],
            ),
          ),
          tile(
            Icons.wifi_tethering_rounded,
            'Wake the laptop (Wake-on-LAN)',
            'Sent from this phone; the laptop must be off or asleep on the same network and have Wake-on-LAN enabled.',
            () => _wake(context),
          ),
          const Text(
            'LAPLINK can lock Windows but never unlock it or bypass the sign-in screen.',
            style: TextStyle(color: AppTheme.secondary, fontSize: 11),
          ),
        ],
      ),
    );
  }
}
