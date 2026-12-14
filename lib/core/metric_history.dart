import 'dart:collection';

/// Rolling history of live metrics for the *current app session* (nothing is persisted).
/// Fixed capacity: the oldest sample is dropped first, so memory use is bounded.
class MetricHistory {
  MetricHistory({this.capacity = 300}) : assert(capacity > 0);
  final int capacity;

  final List<double> _cpu = [];
  final List<double> _mem = [];
  final List<double> _down = [];
  final List<double> _up = [];
  final List<double> _gpu = [];

  UnmodifiableListView<double> get cpu => UnmodifiableListView(_cpu);
  UnmodifiableListView<double> get memory => UnmodifiableListView(_mem);
  UnmodifiableListView<double> get netDown => UnmodifiableListView(_down);
  UnmodifiableListView<double> get netUp => UnmodifiableListView(_up);

  /// Only contains samples taken while a GPU reading was available.
  UnmodifiableListView<double> get gpu => UnmodifiableListView(_gpu);

  int get length => _cpu.length;

  void add({
    required double cpu,
    required double memory,
    required num netDownBytesPerSec,
    required num netUpBytesPerSec,
    double? gpu,
  }) {
    _push(_cpu, cpu);
    _push(_mem, memory);
    _push(_down, netDownBytesPerSec.toDouble());
    _push(_up, netUpBytesPerSec.toDouble());
    if (gpu != null) _push(_gpu, gpu);
  }

  void clear() {
    _cpu.clear();
    _mem.clear();
    _down.clear();
    _up.clear();
    _gpu.clear();
  }

  void _push(List<double> list, double v) {
    list.add(v);
    if (list.length > capacity) list.removeRange(0, list.length - capacity);
  }
}
