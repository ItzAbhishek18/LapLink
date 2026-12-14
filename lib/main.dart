import 'package:flutter/material.dart';

import 'app.dart';
import 'core/services/device_registry.dart';
import 'core/services/prefs.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Prefs.instance.init();
  await DeviceRegistry.instance.init();
  runApp(const LaplinkApp());
}
