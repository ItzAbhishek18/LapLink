import 'package:flutter_test/flutter_test.dart';
import 'package:laplink/core/models/system_stats.dart';
import 'package:laplink/core/networking/protocol.dart';
import 'package:laplink/core/utils/format.dart';
import 'package:laplink/core/utils/metric_history.dart';
import 'package:laplink/core/utils/pair_uri.dart';

final _fp = 'ab' * 32;

Map<String, dynamic> _stats({Object? gpu, Object? battery}) => {
  'hostname': 'NITRO',
  'os': 'Windows 11',
  'cpu_name': 'CPU',
  'cpu_percent': 12.5,
  'memory': {'total': 16000, 'used': 8000, 'available': 8000, 'percent': 50.0},
  'disks': [
    {'mount': 'C:\\', 'total': 100, 'used': 90, 'free': 10, 'percent': 90.0},
  ],
  'gpu': gpu,
  'battery': battery,
  'network': {
    'ip': '192.168.1.4',
    'ssid': null,
    'connection': 'other',
    'up_bytes_per_s': 5,
    'down_bytes_per_s': 9,
  },
  'uptime_seconds': 100,
  'macs': [
    {'adapter': 'Wi-Fi', 'mac': 'AA:BB:CC:DD:EE:FF'},
  ],
};

void main() {
  group('protocol', () {
    test('parses ok / error responses', () {
      final ok = Incoming.parse(
        '{"type":"response","id":"c1","status":"ok","payload":{"a":1}}',
      )!;
      expect(ok.ok, true);
      expect(ok.id, 'c1');
      expect(ok.payload['a'], 1);
      final bad = Incoming.parse(
        '{"type":"response","id":"c2","status":"error","error":{"code":"read_only","message":"nope"}}',
      )!;
      expect(bad.ok, false);
      expect(bad.errorCode, 'read_only');
      expect(bad.errorMessage, 'nope');
    });
    test('events, hello, bye and garbage', () {
      final e = Incoming.parse(
        '{"type":"event","module":"system","event":"stats","payload":{"x":1}}',
      )!;
      expect(e.module, 'system');
      expect(e.event, 'stats');
      expect(
        Incoming.parse('{"type":"hello","status":"connected"}')!.type,
        'hello',
      );
      expect(
        Incoming.parse('{"type":"bye","reason":"agent_stopping"}')!.type,
        'bye',
      );
      expect(Incoming.parse('not json'), isNull);
      expect(Incoming.parse('[1,2]'), isNull);
      expect(Incoming.parse('{"type":"mystery"}')!.type, 'unknown');
    });
    test('command envelope', () {
      final c = buildCommand('c9', 'media', 'mute', {}, nowMs: 5);
      expect(c['type'], 'command');
      expect(c['module'], 'media');
      expect(c['timestamp'], 5);
      expect(c.containsKey('ack'), false);
      expect(
        buildCommand('', 'mouse', 'move', {'dx': 1}, ack: false)['ack'],
        false,
      );
      expect(
        buildCommand('', 'mouse', 'move', {}, ack: false).containsKey('id'),
        false,
      ); // agent rejects an empty id
      expect(buildCommand('c1', 'media', 'mute', {})['id'], 'c1');
    });
    test('screen frame header', () {
      final f = ScreenFrame.parse([
        1,
        0x01,
        0x40,
        0x00,
        0x5A,
        0xFF,
        0xD8,
        0x01,
      ])!;
      expect(f.width, 320);
      expect(f.height, 90);
      expect(f.jpeg[0], 0xFF);
      expect(ScreenFrame.parse([2, 0, 0, 0, 0, 0, 0]), isNull);
      expect(ScreenFrame.parse([1, 0]), isNull);
    });
  });

  group('models', () {
    test('unavailable values stay null instead of being invented', () {
      final s = SystemStats.fromJson(_stats());
      expect(s.gpu, isNull);
      expect(s.battery, isNull);
      expect(s.cpuTemperatureC, isNull);
      expect(s.macs[0], 'AA:BB:CC:DD:EE:FF');
    });
    test('gpu and battery parse, N/A fields null', () {
      final s = SystemStats.fromJson(
        _stats(
          gpu: {
            'name': 'RTX',
            'percent': null,
            'temperature_c': 60.0,
            'memory_used_mb': 1.0,
            'memory_total_mb': 2.0,
          },
          battery: {'percent': 50, 'charging': true, 'seconds_left': null},
        ),
      );
      expect(s.gpu!.percent, isNull);
      expect(s.gpu!.temperatureC, 60.0);
      expect(s.battery!.charging, true);
      expect(s.battery!.secondsLeft, isNull);
    });
  });

  group('pairing link', () {
    String uri({
      String pin = '123456',
      String fp = '',
      String tls = '1',
      String host = '192.168.1.4',
      String port = '8765',
    }) =>
        'laplink://pair?host=$host&port=$port&pin=$pin&id=abc&name=NITRO&tls=$tls&fp=${fp.isEmpty ? _fp : fp}';
    test('valid TLS link', () {
      final p = PairLink.parse(uri())!;
      expect(p.host, '192.168.1.4');
      expect(p.port, 8765);
      expect(p.fingerprint, _fp);
      expect(p.tls, true);
    });
    test('rejects malformed links', () {
      expect(PairLink.parse(uri(pin: '12')), isNull);
      expect(PairLink.parse(uri(port: '99999')), isNull);
      expect(PairLink.parse(uri(host: 'bad host/x')), isNull);
      expect(
        PairLink.parse(uri(fp: 'zz')),
        isNull,
      ); // TLS link without a valid certificate fingerprint
      expect(
        PairLink.parse('https://evil.example/pair?host=a&port=1&pin=123456'),
        isNull,
      );
      expect(PairLink.parse('nonsense'), isNull);
    });
    test('a plain (non-TLS) link needs no fingerprint', () {
      expect(
        PairLink.parse(
          'laplink://pair?host=10.0.0.2&port=8765&pin=123456&tls=0',
        ),
        isNotNull,
      );
    });
  });

  group('utils', () {
    test('format', () {
      expect(formatBytes(1536), '1.5 KB');
      expect(formatBytes(5), '5 B');
      expect(formatUptime(90061), '1d 1h');
      expect(shortFingerprint('1f97af5475f543f1aabb'), '1F97 AF54 75F5 43F1');
    });
    test('history is bounded and keeps newest', () {
      final h = MetricHistory(capacity: 3);
      for (var i = 1; i <= 5; i++) {
        h.add(cpu: i.toDouble(), memory: 0, down: 0, up: 0);
      }
      expect(h.cpu.toList(), [3.0, 4.0, 5.0]);
      h.add(cpu: 1, memory: 1, down: 0, up: 0, gpu: 7);
      expect(h.gpu.toList(), [7.0]);
      h.clear();
      expect(h.length, 0);
    });
  });
}
