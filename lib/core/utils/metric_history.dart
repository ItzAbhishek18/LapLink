import 'dart:collection';

/// Rolling session history (never persisted). Oldest samples are dropped first.
class MetricHistory {
  MetricHistory({this.capacity = 300});
  final int capacity;
  final List<double> _cpu = [], _mem = [], _down = [], _up = [], _gpu = [];

  UnmodifiableListView<double> get cpu => UnmodifiableListView(_cpu);
  UnmodifiableListView<double> get memory => UnmodifiableListView(_mem);
  UnmodifiableListView<double> get netDown => UnmodifiableListView(_down);
  UnmodifiableListView<double> get netUp => UnmodifiableListView(_up);
  UnmodifiableListView<double> get gpu => UnmodifiableListView(_gpu);
  int get length => _cpu.length;

  void add({
    required double cpu,
    required double memory,
    required num down,
    required num up,
    double? gpu,
  }) {
    _push(_cpu, cpu);
    _push(_mem, memory);
    _push(_down, down.toDouble());
    _push(_up, up.toDouble());
    if (gpu != null) _push(_gpu, gpu);
  }

  void clear() {
    for (final l in [_cpu, _mem, _down, _up, _gpu]) {
      l.clear();
    }
  }

  void _push(List<double> l, double v) {
    l.add(v);
    if (l.length > capacity) l.removeRange(0, l.length - capacity);
  }
}
