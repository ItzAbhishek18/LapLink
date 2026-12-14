import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../wigets/control_tile.dart';
import 'controls_registry.dart';

/// Controls section: everything that drives the laptop.
class ControlsTab extends StatelessWidget {
  const ControlsTab({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          const Text('Controls', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          const Text(
            'Use your phone as a touchpad, keyboard and remote screen.',
            style: TextStyle(color: AppTheme.secondary, fontSize: 12),
          ),
          const SizedBox(height: 16),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 1.45,
            children: [
              for (final e in kControls)
                ControlTile(
                  icon: e.icon,
                  title: e.title,
                  subtitle: e.subtitle,
                  onTap: () => openControl(context, e),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
