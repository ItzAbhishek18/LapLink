import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:laplink/core/protocol_utils.dart';
import 'package:laplink/core/models/system_stats.dart';
import 'package:laplink/core/utils/format.dart';

void main() {
  group('SystemStats', () {
    final base = <String, dynamic>{
      'hostname': 'NITRO',
      'os': 'Windows 11 (10.0.26100)',
      'cpu_name': 'Intel Core i5-13420H',
      'cores_physical': 8,
      'cores_logical': 12,
      'cpu_percent': 12.5,
      'cpu_freq_mhz': 2100,
      'memory': {'total': 17179869184, 'used': 8589934592, 'available': 8589934592, 'percent': 50.0},
      'disks': [
        {'mount': 'C:\\', 'total': 100, 'used': 40, 'free': 60, 'percent': 40.0}
      ],
      'battery': {'percent': 80, 'charging': true, 'seconds_left': null},
      'network': {'ip': '192.168.1.4', 'ssid': 'Home', 'up_bytes_per_s': 10, 'down_bytes_per_s': 20},
      'uptime_seconds': 3700,
      'temperature_c': null,
    };

    test('parses a full snapshot', () {
      final s = SystemStats.fromJson(base);
      expect(s.cpuPercent, 12.5);
      expect(s.batteryPercent, 80);
      expect(s.charging, true);
      expect(s.disks.single.mount, 'C:\\');
      expect(s.temperatureC, isNull); // never invented
    });

    test('missing battery stays null', () {
      final s = SystemStats.fromJson({...base, 'battery': null});
      expect(s.batteryPercent, isNull);
      expect(s.charging, isNull);
    });

    test('formatters', () {
      expect(formatBytes(1536), '1.5 KB');
      expect(formatUptime(3700), '1h 1m');
      expect(formatUptime(90000), '1d 1h');
    });
  });

  group('protocol utils', () {
    test('backoff grows then caps at 30 s', () {
      expect([for (var i = 0; i < 8; i++) backoffSeconds(i)], [1, 2, 4, 8, 16, 30, 30, 30]);
    });

    test('screen frame header', () {
      final data = Uint8List.fromList([1, 0x01, 0x40, 0x00, 0xB4, 0xFF, 0xD8]);
      final f = ScreenFrame.parse(data)!;
      expect(f.width, 320);
      expect(f.height, 180);
      expect(f.jpeg.length, 2);
      expect(ScreenFrame.parse(Uint8List.fromList([2, 0, 0, 0, 0, 0])), isNull);
    });

    test('touch mapping with letterboxing', () {
      // 16:9 image in a 400x400 box => 400x225 centred, 87.5 px bars top/bottom
      final c = mapToImage(touchX: 200, touchY: 200, boxW: 400, boxH: 400, imgW: 1600, imgH: 900)!;
      expect(c.x, closeTo(0.5, 1e-9));
      expect(c.y, closeTo(0.5, 1e-9));
      expect(mapToImage(touchX: 200, touchY: 10, boxW: 400, boxH: 400, imgW: 1600, imgH: 900), isNull);
    });
  });
}
