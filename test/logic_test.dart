import 'package:flutter_test/flutter_test.dart';
import 'package:laplink/core/models/system_stats.dart';
import 'package:laplink/core/utils/metric_history.dart';
import 'package:laplink/features/assistant/analyzer.dart';
import 'package:laplink/features/touchpad/touchpad_engine.dart';
import 'package:laplink/features/voice/voice_parser.dart';

SystemStats _s({
  double cpu = 10,
  double mem = 40,
  double disk = 50,
  BatteryInfo? bat,
  GpuInfo? gpu,
  int up = 100,
}) => SystemStats(
  hostname: 'h',
  os: 'w',
  cpuName: 'c',
  cpuPercent: cpu,
  memory: MemInfo(1000, (mem * 10).round(), 1000 - (mem * 10).round(), mem),
  disks: [
    DiskInfo(
      'C:\\',
      1000,
      (disk * 10).round(),
      1000 - (disk * 10).round(),
      disk,
    ),
  ],
  network: const NetInfo(null, null, 'none', 0, 0),
  uptimeSeconds: up,
  battery: bat,
  gpu: gpu,
);

List<PadAction> _run(TouchpadEngine e, List<List<num>> ev) {
  // each event: [kind(0=down,1=move,2=up), id, x, y, t]
  final out = <PadAction>[];
  for (final v in ev) {
    final id = v[1].toInt(),
        x = v[2].toDouble(),
        y = v[3].toDouble(),
        t = v[4].toInt();
    out.addAll(
      v[0] == 0
          ? e.down(id, x, y, t)
          : v[0] == 1
          ? e.move(id, x, y, t)
          : e.up(id, x, y, t),
    );
  }
  return out;
}

void main() {
  group('touchpad engine', () {
    test('quick tap = left click', () {
      final a = _run(TouchpadEngine(), [
        [0, 1, 50, 50, 0],
        [2, 1, 50, 50, 100],
      ]);
      expect(a.length, 1);
      expect(a[0] is PadClick && (a[0] as PadClick).button == 'left', true);
    });
    test('slow press is not a click', () {
      expect(
        _run(TouchpadEngine(), [
          [0, 1, 50, 50, 0],
          [2, 1, 50, 50, 600],
        ]).length,
        0,
      );
    });
    test('movement is scaled by sensitivity and sub-pixels are not lost', () {
      final e = TouchpadEngine(sensitivity: 2);
      final a = _run(e, [
        [0, 1, 0, 0, 0],
        [1, 1, 30, 0, 16],
        [1, 1, 60, 0, 32],
        [2, 1, 60, 0, 300],
      ]);
      final moved = a.whereType<PadMove>().fold<int>(0, (s, m) => s + m.dx);
      expect(moved > 60, true);
      expect(a.whereType<PadClick>().length, 0);
    });
    test(
      'jitter inside the slop radius does not move the pointer or break a tap',
      () {
        final a = _run(TouchpadEngine(), [
          [0, 1, 50, 50, 0],
          [1, 1, 52, 51, 20],
          [2, 1, 52, 51, 90],
        ]);
        expect(a.whereType<PadMove>().length, 0);
        expect(a.whereType<PadClick>().length, 1);
      },
    );
    test('tap then touch-and-move = drag, released on lift', () {
      final e = TouchpadEngine();
      final a = _run(e, [
        [0, 1, 50, 50, 0],
        [2, 1, 50, 50, 80],
        [0, 1, 50, 50, 200],
        [1, 1, 80, 50, 230],
        [1, 1, 120, 50, 260],
        [2, 1, 120, 50, 300],
      ]);
      final kinds = a.map((x) => x.runtimeType.toString()).toList();
      expect(kinds.first, 'PadClick');
      expect(kinds.contains('PadDrag'), true);
      final drags = a.whereType<PadDrag>().toList();
      expect(drags[0].down, true);
      expect(drags.last.down, false);
      expect(e.isDragging, false);
    });
    test('no drag when the second touch comes too late', () {
      final a = _run(TouchpadEngine(), [
        [0, 1, 50, 50, 0],
        [2, 1, 50, 50, 80],
        [0, 1, 50, 50, 900],
        [1, 1, 90, 50, 930],
        [2, 1, 90, 50, 960],
      ]);
      expect(a.whereType<PadDrag>().length, 0);
    });
    test('two-finger vertical drag scrolls; natural scroll inverts', () {
      List<PadAction> scroll(bool natural) =>
          _run(TouchpadEngine(naturalScroll: natural), [
            [0, 1, 40, 100, 0],
            [0, 2, 100, 100, 5],
            [1, 1, 40, 140, 30],
            [1, 2, 100, 140, 30],
            [1, 1, 40, 180, 60],
            [1, 2, 100, 180, 60],
            [2, 1, 40, 180, 400],
            [2, 2, 100, 180, 400],
          ]);
      final a = scroll(false)
          .whereType<PadScroll>()
          .fold<double>(0, (s, m) => s + m.dy);
      final b = scroll(true)
          .whereType<PadScroll>()
          .fold<double>(0, (s, m) => s + m.dy);
      expect(a != 0, true);
      expect(a, -b);
      expect(scroll(false).whereType<PadClick>().length, 0);
    });
    test('pinch zooms instead of scrolling', () {
      final a = _run(TouchpadEngine(), [
        [0, 1, 100, 100, 0],
        [0, 2, 140, 100, 5],
        [1, 1, 80, 100, 30],
        [1, 2, 160, 100, 30],
        [1, 1, 40, 100, 60],
        [1, 2, 200, 100, 60],
        [2, 1, 40, 100, 400],
        [2, 2, 200, 100, 400],
      ]);
      expect(a.whereType<PadZoom>().isNotEmpty, true);
      expect(a.whereType<PadScroll>().length, 0);
    });
    test('quick two-finger tap = right click', () {
      final a = _run(TouchpadEngine(), [
        [0, 1, 40, 100, 0],
        [0, 2, 100, 100, 10],
        [2, 1, 40, 100, 90],
        [2, 2, 100, 100, 95],
      ]);
      expect(a.length, 1);
      expect((a[0] as PadClick).button, 'right');
    });
    test('tap-to-click can be disabled', () {
      expect(
        _run(TouchpadEngine(tapToClick: false), [
          [0, 1, 5, 5, 0],
          [2, 1, 5, 5, 50],
        ]).length,
        0,
      );
    });
  });

  group('voice commands', () {
    test('launch variants', () {
      expect(parseVoice('Open Chrome')!.appName, 'chrome');
      expect(
        parseVoice('please launch Spotify on my laptop')!.appName,
        'spotify',
      );
      expect(
        parseVoice('start the visual studio code app')!.appName,
        'visual studio code',
      );
    });
    test('media and volume', () {
      expect(parseVoice('Mute my laptop')!.mediaAction, 'mute');
      expect(parseVoice('increase volume')!.kind, VoiceKind.volume);
      expect(parseVoice('increase volume')!.up, true);
      expect(parseVoice('turn down the volume')!.up, false);
      expect(parseVoice('next song')!.mediaAction, 'next');
      expect(parseVoice('pause')!.mediaAction, 'play_pause');
    });
    test(
      'disruptive commands always need confirmation, harmless ones do not',
      () {
        for (final t in [
          'lock my laptop',
          'shut down',
          'restart the computer',
          'go to sleep',
        ]) {
          expect(parseVoice(t)!.needsConfirmation, true);
        }
        expect(parseVoice('mute')!.needsConfirmation, false);
        expect(parseVoice('open chrome')!.needsConfirmation, false);
      },
    );
    test('monitoring and unknown speech', () {
      expect(
        parseVoice('show laptop performance')!.kind,
        VoiceKind.showMonitoring,
      );
      expect(parseVoice('tell me a joke'), isNull);
      expect(parseVoice('   '), isNull);
    });
    test('app name matching prefers exact, then prefix, then contains', () {
      final apps = [
        (id: '1', name: 'Spotify Helper'),
        (id: '2', name: 'Spotify'),
        (id: '3', name: 'Google Chrome'),
      ];
      expect(matchAppId('spotify', apps), '2');
      expect(matchAppId('chrome', apps), '3');
      expect(matchAppId('google chrome', apps), '3');
      expect(matchAppId('firefox', apps), isNull);
    });
  });

  group('assistant', () {
    test(
      'healthy laptop yields no insights',
      () => expect(analyze(_s()).length, 0),
    );
    test('flags full memory and drive as critical with measured values', () {
      final r = analyze(_s(mem: 95, disk: 95));
      expect(r.where((i) => i.severity == Severity.critical).length, 2);
      expect(r.any((i) => i.measured.contains('95%')), true);
      expect(
        r.every((i) => i.advice.isNotEmpty && i.measured.isNotEmpty),
        true,
      );
    });
    test('sustained CPU uses history, a single spike does not', () {
      final spike = MetricHistory();
      for (var i = 0; i < 10; i++) {
        spike.add(cpu: i == 9 ? 99 : 10, memory: 0, down: 0, up: 0);
      }
      expect(analyze(_s(cpu: 99), history: spike).length, 0);
      final busy = MetricHistory();
      for (var i = 0; i < 10; i++) {
        busy.add(cpu: 95, memory: 0, down: 0, up: 0);
      }
      expect(analyze(_s(cpu: 95), history: busy).length, 1);
    });
    test('battery rules respect charging', () {
      expect(
        analyze(_s(bat: const BatteryInfo(10, false, null))).first.severity,
        Severity.critical,
      );
      expect(analyze(_s(bat: const BatteryInfo(10, true, null))).length, 0);
    });
    test('answers never invent data and need a connection', () {
      expect(answer('why is it slow', null).contains('connection'), true);
      expect(answer('battery', _s()), 'This laptop reports no battery.');
      expect(answer('storage', _s(disk: 50)).startsWith('Measured:'), true);
      expect(
        answer('why is my laptop slow', _s(mem: 96)).contains('Suggestion:'),
        true,
      );
    });
  });
}
