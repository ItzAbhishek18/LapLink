import 'package:flutter/material.dart';

import 'core/services/device_registry.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/pairing/pairing_screen.dart';
import 'shared/themes/app_theme.dart';

class LaplinkApp extends StatelessWidget {
  const LaplinkApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'LAPLINK',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark,
    home: ListenableBuilder(
      listenable: DeviceRegistry.instance,
      builder: (context, _) => DeviceRegistry.instance.profiles.isEmpty
          ? const PairingScreen(firstRun: true)
          : const DashboardScreen(),
    ),
  );
}
