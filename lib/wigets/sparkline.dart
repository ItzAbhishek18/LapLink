import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Minimal dependency-free line graph for session history.
/// [maxY] fixes the scale (e.g. 100 for percentages); when null the scale follows the data.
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
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _SparklinePainter(List<double>.of(values), maxY, color)),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  final List<double> values;
  final double? maxY;
  final Color color;
  _SparklinePainter(this.values, this.maxY, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final Paint grid = Paint()
      ..color = AppTheme.border
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, size.height - 0.5), Offset(size.width, size.height - 0.5), grid);
    if (values.length < 2) return;

    double top = maxY ?? 0;
    if (maxY == null) {
      for (final v in values) {
        if (v > top) top = v;
      }
      if (top <= 0) top = 1;
    }

    final Path line = Path();
    for (int i = 0; i < values.length; i++) {
      final double x = size.width * i / (values.length - 1);
      final double y = size.height - (values[i].clamp(0.0, top) / top) * (size.height - 2) - 1;
      if (i == 0) {
        line.moveTo(x, y);
      } else {
        line.lineTo(x, y);
      }
    }
    final Path fill = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(fill, Paint()..color = color.withValues(alpha: 0.14));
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
  bool shouldRepaint(covariant _SparklinePainter old) =>
      old.values.length != values.length ||
      (values.isNotEmpty && old.values.isNotEmpty && old.values.last != values.last) ||
      old.color != color ||
      old.maxY != maxY;
}
