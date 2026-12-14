import '../../core/models/system_stats.dart';
import '../../core/utils/format.dart';
import '../../core/utils/metric_history.dart';

enum Severity { info, warning, critical }

/// One finding. [measured] states only what was measured; [advice] is a suggestion (a rule of thumb, not a measurement).
class Insight {
  final Severity severity;
  final String title;
  final String measured;
  final String advice;
  const Insight(this.severity, this.title, this.measured, this.advice);
}

double _avgLast(List<double> v, int n) {
  if (v.isEmpty) return 0;
  final s = v.length > n ? v.sublist(v.length - n) : v;
  return s.reduce((a, b) => a + b) / s.length;
}

/// Rule-based analysis. No network, no AI service, and it never executes anything.
List<Insight> analyze(SystemStats s, {MetricHistory? history}) {
  final out = <Insight>[];
  final cpuAvg = history != null && history.length >= 5
      ? _avgLast(history.cpu, 10)
      : s.cpuPercent;
  if (cpuAvg >= 85) {
    out.add(
      Insight(
        Severity.warning,
        'CPU is under heavy load',
        'CPU averaged ${cpuAvg.round()}% recently.',
        'Open Monitoring > Top processes to see what is using it, close it, or wait for a background task (updates, indexing, antivirus scan) to finish.',
      ),
    );
  }
  if (s.memory.percent >= 90) {
    out.add(
      Insight(
        Severity.critical,
        'Memory is almost full',
        '${s.memory.percent.round()}% used, ${formatBytes(s.memory.available)} available.',
        'Close browser tabs or large apps (see Top processes, sorted by memory). A restart clears leaked memory.',
      ),
    );
  } else if (s.memory.percent >= 80) {
    out.add(
      Insight(
        Severity.warning,
        'Memory use is high',
        '${s.memory.percent.round()}% used.',
        'Close apps you are not using.',
      ),
    );
  }
  for (final d in s.disks) {
    if (d.percent >= 90) {
      out.add(
        Insight(
          Severity.critical,
          'Drive ${d.mount} is nearly full',
          '${d.percent.round()}% used, ${formatBytes(d.free)} free.',
          'Delete or move large files, empty the Recycle Bin, or run Windows Storage Sense. Windows slows down when the system drive is full.',
        ),
      );
    } else if (d.percent >= 80) {
      out.add(
        Insight(
          Severity.warning,
          'Drive ${d.mount} is filling up',
          '${d.percent.round()}% used.',
          'Plan a clean-up soon.',
        ),
      );
    }
  }
  final b = s.battery;
  if (b != null) {
    if (b.percent <= 15 && !b.charging) {
      out.add(
        Insight(
          Severity.critical,
          'Battery is low',
          '${b.percent}% and not charging.',
          'Plug in the charger. Lower screen brightness to buy time.',
        ),
      );
    } else if (b.percent <= 30 && !b.charging) {
      out.add(
        Insight(
          Severity.warning,
          'Battery is getting low',
          '${b.percent}% on battery.',
          'Consider plugging in soon.',
        ),
      );
    }
  }
  final g = s.gpu;
  if (g != null && (g.temperatureC ?? 0) >= 85) {
    out.add(
      Insight(
        Severity.warning,
        'GPU is running hot',
        'GPU at ${g.temperatureC!.round()} °C.',
        'Check that vents are clear, use a hard surface or cooling pad, and lower in-game settings.',
      ),
    );
  }
  if (s.uptimeSeconds >= 14 * 86400) {
    out.add(
      Insight(
        Severity.info,
        'Laptop has not restarted for a while',
        'Uptime ${formatUptime(s.uptimeSeconds)}.',
        'Restarting applies pending updates and frees memory. Do it when convenient.',
      ),
    );
  }
  return out;
}

/// Plain-language answer to a few common questions, built only from [analyze] and the live numbers.
String answer(String question, SystemStats? s, {MetricHistory? history}) {
  final q = question.toLowerCase();
  if (s == null)
    return 'I need a live connection to your laptop to look at its numbers. Connect first, then ask again.';
  final insights = analyze(s, history: history);
  String list(Iterable<Insight> i) => i
      .map((e) => '• ${e.title}: ${e.measured} Suggestion: ${e.advice}')
      .join('\n');
  if (RegExp(r'slow|lag|performance|freez|hang').hasMatch(q)) {
    final rel = insights.where((i) => i.severity != Severity.info);
    return rel.isEmpty
        ? 'Measured: CPU ${s.cpuPercent.round()}%, memory ${s.memory.percent.round()}%. Nothing looks overloaded right now. If it still feels slow, check Top processes while the slowness is happening.'
        : 'Possible causes based on current measurements:\n${list(rel)}';
  }
  if (q.contains('battery')) {
    final b = s.battery;
    if (b == null) return 'This laptop reports no battery.';
    final left = b.secondsLeft != null
        ? ' About ${formatUptime(b.secondsLeft!)} remaining (Windows estimate).'
        : '';
    return 'Measured: battery ${b.percent}%, ${b.charging ? 'charging' : 'on battery'}.$left';
  }
  if (RegExp(r'storage|disk|space|drive').hasMatch(q)) {
    return s.disks
        .map(
          (d) =>
              'Measured: ${d.mount} ${d.percent.round()}% used, ${formatBytes(d.free)} free.',
        )
        .join('\n');
  }
  if (RegExp(r'memory|ram').hasMatch(q)) {
    return 'Measured: ${s.memory.percent.round()}% of ${formatBytes(s.memory.total)} in use.';
  }
  if (q.contains('how') &&
      RegExp(r'file|transfer|download|upload').hasMatch(q)) {
    return 'Open Controls > Files. Tap a file to see details and download it; use the upload button (inside a writable folder such as Downloads or Inbox) to send a file to the laptop.';
  }
  if (q.contains('how') && RegExp(r'pair|connect').hasMatch(q)) {
    return 'On the laptop run "python -m laplink_agent pair", then scan the QR code in the app (Devices > Add laptop).';
  }
  return insights.isEmpty
      ? 'Everything I can measure looks normal. Try asking: "why is my laptop slow?", "battery", "storage" or "memory".'
      : 'Things worth a look:\n${list(insights)}';
}
