import 'dart:async';

import 'package:flutter/material.dart';

import '../features/monitoring/monitor_screen.dart';
import '../features/devices/devices_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/dashboard/controls_tab.dart';
import '../features/dashboard/overview_tab.dart';
import '../../core/networking/connection_service.dart';
import '../../shared/widgets/common.dart';

/// Dashboard 2.0: Overview, Controls, Monitoring, Devices, Settings. Tabs are built on first visit, then kept alive.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _i = 0;
  final _visited = <int>{0};
  final _link = ConnectionService.instance;
  StreamSubscription<dynamic>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = _link.events.listen((e) {
      if (e.module == 'notifications' && e.event == 'new' && mounted) {
        final t =
            '${e.payload['title'] ?? ''}${(e.payload['body'] ?? '').toString().isEmpty ? '' : ' – ${e.payload['body']}'}';
        showMsg(context, t);
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Widget _tab(int i) {
    if (!_visited.contains(i)) return const SizedBox.shrink();
    return switch (i) {
      0 => const OverviewTab(),
      1 => const ControlsTab(),
      2 => MonitorScreen(active: _i == 2),
      3 => DevicesScreen(active: _i == 3),
      _ => const SettingsScreen(),
    };
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(
      index: _i,
      children: [for (var i = 0; i < 5; i++) _tab(i)],
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _i,
      onDestinationSelected: (v) => setState(() {
        _i = v;
        _visited.add(v);
      }),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.space_dashboard_outlined),
          selectedIcon: Icon(Icons.space_dashboard_rounded),
          label: 'Overview',
        ),
        NavigationDestination(
          icon: Icon(Icons.touch_app_outlined),
          selectedIcon: Icon(Icons.touch_app_rounded),
          label: 'Controls',
        ),
        NavigationDestination(
          icon: Icon(Icons.monitor_heart_outlined),
          selectedIcon: Icon(Icons.monitor_heart_rounded),
          label: 'Monitoring',
        ),
        NavigationDestination(
          icon: Icon(Icons.devices_other_outlined),
          selectedIcon: Icon(Icons.devices_other_rounded),
          label: 'Devices',
        ),
        NavigationDestination(
          icon: Icon(Icons.settings_outlined),
          selectedIcon: Icon(Icons.settings_rounded),
          label: 'Settings',
        ),
      ],
    ),
  );
}