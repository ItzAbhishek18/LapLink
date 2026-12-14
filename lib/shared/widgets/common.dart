import 'package:flutter/material.dart';

import '../../core/networking/connection_service.dart';
import '../../core/networking/protocol.dart';
import '../themes/app_theme.dart';

void showMsg(BuildContext c, String m) {
  ScaffoldMessenger.of(c)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(m), behavior: SnackBarBehavior.floating),
    );
}

/// Runs a laptop command and shows a friendly message on failure. Returns the payload or null.
Future<Map<String, dynamic>?> run(
  BuildContext c,
  String module,
  String action, [
  Map<String, dynamic> p = const {},
  String? okMsg,
]) async {
  try {
    final r = await ConnectionService.instance.call(module, action, p);
    if (okMsg != null && c.mounted) showMsg(c, okMsg);
    return r;
  } on LaplinkException catch (e) {
    if (c.mounted) showMsg(c, _friendly(e));
    return null;
  }
}

String _friendly(LaplinkException e) {
  switch (e.code) {
    case 'consent_required':
      return 'Turn clipboard sync on first (Controls > Clipboard).';
    case 'module_disabled':
      return 'This feature is disabled on the laptop.';
    case 'permission_denied':
    case 'read_only':
      return e.message;
    default:
      return e.message;
  }
}

Future<bool> confirmAction(
  BuildContext c, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  bool danger = true,
}) async {
  final r = await showDialog<bool>(
    context: c,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: danger ? AppTheme.danger : AppTheme.primary,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return r == true;
}

class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: padding,
          width: double.infinity,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppTheme.border),
          ),
          child: child,
        ),
      ),
    ),
  );
}

class SectionLabel extends StatelessWidget {
  final String text;
  const SectionLabel(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 8),
    child: Text(
      text.toUpperCase(),
      style: const TextStyle(
        fontSize: 11,
        letterSpacing: 1.4,
        fontWeight: FontWeight.bold,
        color: AppTheme.secondary,
      ),
    ),
  );
}

class KV extends StatelessWidget {
  final String k, v;
  const KV(this.k, this.v, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Text(
          k,
          style: const TextStyle(color: AppTheme.secondary, fontSize: 12),
        ),
        const Spacer(),
        Flexible(
          child: Text(
            v,
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 13),
          ),
        ),
      ],
    ),
  );
}

/// Usage bar: green normally, amber above 75 %, red above 90 % (inverted for battery).
class UsageBar extends StatelessWidget {
  final double value; // 0..1
  final String label;
  final bool invert;
  const UsageBar(this.value, {super.key, this.label = '', this.invert = false});
  @override
  Widget build(BuildContext context) {
    final v = invert ? 1 - value : value;
    final color = v > 0.9
        ? AppTheme.danger
        : (v > 0.75 ? AppTheme.warning : AppTheme.success);
    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: value.clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: AppTheme.border,
              color: color,
            ),
          ),
        ),
        if (label.isNotEmpty) ...[const SizedBox(width: 10), Text(label)],
      ],
    );
  }
}

class Sparkline extends StatelessWidget {
  final List<double> values;
  final double? maxY;
  final Color color;
  final double height;
  const Sparkline({
    super.key,
    required this.values,
    this.maxY,
    this.color = AppTheme.primary,
    this.height = 44,
  });
  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: double.infinity,
    child: CustomPaint(
      painter: _SparkPainter(List<double>.of(values), maxY, color),
    ),
  );
}

class _SparkPainter extends CustomPainter {
  final List<double> v;
  final double? maxY;
  final Color color;
  _SparkPainter(this.v, this.maxY, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawLine(
      Offset(0, size.height - .5),
      Offset(size.width, size.height - .5),
      Paint()..color = AppTheme.border,
    );
    if (v.length < 2) return;
    double top = maxY ?? 0;
    if (maxY == null) {
      for (final x in v) {
        if (x > top) top = x;
      }
      if (top <= 0) top = 1;
    }
    final line = Path();
    for (var i = 0; i < v.length; i++) {
      final x = size.width * i / (v.length - 1);
      final y =
          size.height - (v[i].clamp(0.0, top) / top) * (size.height - 2) - 1;
      i == 0 ? line.moveTo(x, y) : line.lineTo(x, y);
    }
    final fill = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(fill, Paint()..color = color.withValues(alpha: .14));
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _SparkPainter o) =>
      o.v.length != v.length ||
      (v.isNotEmpty && o.v.isNotEmpty && o.v.last != v.last) ||
      o.maxY != maxY;
}

/// Small pill showing the live connection state.
class StatusPill extends StatelessWidget {
  final LinkState state;
  const StatusPill(this.state, {super.key});
  @override
  Widget build(BuildContext context) {
    final (String t, Color c) = switch (state) {
      LinkState.connected => ('ONLINE', AppTheme.success),
      LinkState.connecting => ('CONNECTING', AppTheme.warning),
      LinkState.reconnecting => ('RECONNECTING', AppTheme.warning),
      LinkState.authFailed => ('NOT AUTHORISED', AppTheme.danger),
      LinkState.replaced => ('OTHER SESSION', AppTheme.warning),
      LinkState.idle => ('OFFLINE', AppTheme.secondary),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        t,
        style: TextStyle(
          color: c,
          fontSize: 10,
          fontWeight: FontWeight.bold,
          letterSpacing: 1,
        ),
      ),
    );
  }
}

/// Shown on screens that need a live connection.
class NeedsConnection extends StatelessWidget {
  final Widget child;
  const NeedsConnection({super.key, required this.child});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ConnectionService.instance,
    builder: (context, _) {
      final l = ConnectionService.instance;
      if (l.isConnected) return child;
      final msg = switch (l.state) {
        LinkState.authFailed =>
          'The laptop no longer trusts this phone. Pair it again from Devices.',
        LinkState.reconnecting => 'Connection lost. Reconnecting…',
        LinkState.connecting => 'Connecting…',
        LinkState.replaced => 'Another session for this phone took over. Tap reconnect to use it here.',
        LinkState.idle =>
          l.profile == null ? 'No laptop paired yet.' : 'Not connected.',
        LinkState.connected => '',
      };
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.link_off_rounded,
                size: 44,
                color: AppTheme.secondary,
              ),
              const SizedBox(height: 12),
              Text(
                msg,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.secondary),
              ),
              if (l.profile != null && l.state != LinkState.authFailed) ...[
                const SizedBox(height: 14),
                OutlinedButton(
                  onPressed: l.reconnectNow,
                  child: const Text('Reconnect'),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}
