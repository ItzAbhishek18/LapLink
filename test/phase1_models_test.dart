import 'package:flutter_test/flutter_test.dart';
import 'package:laplink/core/metric_history.dart';
import 'package:laplink/core/recent_list.dart';
import 'package:laplink/core/models/entities.dart';
import 'package:laplink/core/models/system_stats.dart';
import 'package:laplink/core/utils/format.dart';

void main() {
  group('GPU in SystemStats', () {
    final base = <String, dynamic>{
      'hostname': 'NITRO',
      'os': 'Windows 11',
      'cpu_name': 'CPU',
      'cpu_percent': 1.0,
      'memory': {'total': 10, 'used': 5, 'available': 5, 'percent': 50.0},
      'disks': <dynamic>[],
      'battery': null,
      'network': {'up_bytes_per_s': 0, 'down_bytes_per_s': 0},
      'uptime_seconds': 5,
    };

    test('absent or null gpu stays null (never invented)', () {
      expect(SystemStats.fromJson(base).gpu, isNull);
      expect(SystemStats.fromJson({...base, 'gpu': null}).gpu, isNull);
    });

    test('parses a gpu reading including N/A fields', () {
      final g = SystemStats.fromJson({
        ...base,
        'gpu': {
          'name': 'RTX 3060',
          'percent': 17.0,
          'temperature_c': null,
          'memory_used_mb': 812.0,
          'memory_total_mb': 6144.0,
        },
      }).gpu!;
      expect(g.name, 'RTX 3060');
      expect(g.percent, 17.0);
      expect(g.temperatureC, isNull);
      expect(g.memTotalMb, 6144.0);
    });
  });

  group('MetricHistory', () {
    test('keeps only the newest [capacity] samples', () {
      final h = MetricHistory(capacity: 3);
      for (var i = 1; i <= 5; i++) {
        h.add(
          cpu: i.toDouble(),
          memory: 10.0 * i,
          netDownBytesPerSec: i,
          netUpBytesPerSec: 2 * i,
        );
      }
      expect(h.length, 3);
      expect(h.cpu.toList(), [3.0, 4.0, 5.0]);
      expect(h.memory.toList(), [30.0, 40.0, 50.0]);
      expect(h.netUp.toList(), [6.0, 8.0, 10.0]);
    });

    test('gpu samples are recorded only when a reading exists', () {
      final h = MetricHistory();
      h.add(cpu: 1, memory: 1, netDownBytesPerSec: 0, netUpBytesPerSec: 0);
      h.add(
        cpu: 1,
        memory: 1,
        netDownBytesPerSec: 0,
        netUpBytesPerSec: 0,
        gpu: 40,
      );
      expect(h.gpu.toList(), [40.0]);
      expect(h.length, 2);
    });

    test('exposed lists cannot be modified from outside', () {
      final h = MetricHistory()
        ..add(cpu: 1, memory: 1, netDownBytesPerSec: 0, netUpBytesPerSec: 0);
      expect(() => h.cpu.add(99), throwsUnsupportedError);
    });

    test('clear empties everything', () {
      final h = MetricHistory()
        ..add(
          cpu: 1,
          memory: 1,
          netDownBytesPerSec: 0,
          netUpBytesPerSec: 0,
          gpu: 2,
        );
      h.clear();
      expect(h.length, 0);
      expect(h.gpu.isEmpty, true);
    });
  });

  group('process / device / audit models', () {
    test('process list parsing tolerates missing memory', () {
      final list = ProcessInfo.listFromPayload({
        'processes': [
          {
            'pid': 4,
            'name': 'System',
            'cpu_percent': 1.5,
            'memory_bytes': null,
          },
          {
            'pid': 10,
            'name': 'chrome.exe',
            'cpu_percent': 12,
            'memory_bytes': 1048576,
          },
        ],
      });
      expect(list.length, 2);
      expect(list[0].memoryBytes, isNull);
      expect(list[1].cpuPercent, 12.0);
      expect(ProcessInfo.listFromPayload({}), isEmpty);
    });

    test('trusted device parsing', () {
      final d = TrustedDevice.listFromPayload({
        'devices': [
          {
            'id': 'a1',
            'name': 'Pixel',
            'created': 1000,
            'last_seen': 2000.5,
            'online': true,
            'current': true,
          },
          {
            'id': 'b2',
            'name': 'Tablet',
            'created': 1000,
            'last_seen': 1000,
            'online': false,
            'current': false,
          },
        ],
      });
      expect(d.length, 2);
      expect(d[0].isCurrent, true);
      expect(d[0].lastSeen.millisecondsSinceEpoch, 2000500);
      expect(d[1].online, false);
    });

    test('audit event wording and failure flag', () {
      final e = AuditEvent.fromJson({
        'ts': 5,
        'event': 'pair.refused',
        'ok': false,
        'ip': '10.0.0.9',
      });
      expect(e.ok, false);
      expect(e.description, 'Pairing attempt refused');
      expect(
        AuditEvent.fromJson({'ts': 5, 'event': 'something.new'}).description,
        'something.new',
      );
    });

    test('formatAgo', () {
      final now = DateTime(2026, 12, 13, 12);
      expect(
        formatAgo(now.subtract(const Duration(seconds: 20)), now: now),
        'just now',
      );
      expect(
        formatAgo(now.subtract(const Duration(minutes: 5)), now: now),
        '5 min ago',
      );
      expect(
        formatAgo(now.subtract(const Duration(hours: 3)), now: now),
        '3 h ago',
      );
      expect(
        formatAgo(now.subtract(const Duration(days: 2)), now: now),
        '2 d ago',
      );
    });
  });

  group('RecentList', () {
    test('newest first, no duplicates, bounded', () {
      final r = RecentList<String>(max: 3);
      for (final x in ['a', 'b', 'c', 'a', 'd']) {
        r.use(x);
      }
      expect(r.items, ['d', 'a', 'c']);
    });
  });
}
