import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:web_socket_channel/io.dart';

import '../models/device_profile.dart';
import '../models/entities.dart';
import '../models/system_stats.dart';
import '../utils/metric_history.dart';
import 'pinned_http.dart';
import 'protocol.dart';

enum LinkState {
  idle,
  connecting,
  connected,
  reconnecting,
  authFailed,
  replaced,
}

/// The single live connection to the active laptop.
///
/// Reliability: heartbeat (ping every 10 s, link considered dead after 25 s of silence), exponential back-off
/// reconnect, immediate reconnect on network change, deliberate pause while the app is in the background, no retry
/// when the laptop rejected the credentials (revoked/expired) or another phone session replaced this one.
/// Every command is a request with an id, an acknowledgement and a 10 s timeout.
class ConnectionService extends ChangeNotifier with WidgetsBindingObserver {
  ConnectionService._() {
    WidgetsBinding.instance.addObserver(this);
    _net = Connectivity().onConnectivityChanged.listen((_) {
      if (_profile != null && !_paused && state != LinkState.authFailed) {
        _log('Network changed, reconnecting');
        Future<void>.delayed(const Duration(milliseconds: 600), reconnectNow);
      }
    });
  }
  static final ConnectionService instance = ConnectionService._();

  DeviceProfile? _profile;
  DeviceProfile? get profile => _profile;
  LinkState state = LinkState.idle;
  bool get isConnected => state == LinkState.connected;

  String? laptopName, authorizedAs, agentVersion;
  Map<String, List<dynamic>> modules = {};
  SystemStats? stats;
  final MetricHistory history = MetricHistory();
  final List<NotificationItem> inbox = [];
  int? latencyMs;

  /// Called when the laptop's MAC addresses became known/changed, so they can be saved for Wake-on-LAN.
  VoidCallback? onMacsLearned;

  // diagnostics
  int reconnectCount = 0;
  String? lastError;
  DateTime? connectedSince;
  int? lastCloseCode;
  int bytesReceived = 0;
  final List<String> logLines = [];

  final _events = StreamController<Incoming>.broadcast();
  final _frames = StreamController<ScreenFrame>.broadcast();
  Stream<Incoming> get events => _events.stream;
  Stream<ScreenFrame> get frames => _frames.stream;

  IOWebSocketChannel? _ch;
  StreamSubscription? _sub;
  StreamSubscription? _net;
  Timer? _retry, _beat;
  int _gen = 0, _attempt = 0, _seq = 0;
  bool _paused = false, _keepAliveInBackground = false;
  DateTime _lastRx = DateTime.now();
  final Map<String, Completer<Incoming>> _pending = {};
  final Map<String, DateTime> _pingSent = {};

  void _log(String m) {
    logLines.add('${DateTime.now().toIso8601String().substring(11, 19)}  $m');
    if (logLines.length > 80) logLines.removeAt(0);
  }

  /// Screen streaming wants to survive a brief app switch; everything else disconnects in the background.
  set keepAliveInBackground(bool v) => _keepAliveInBackground = v;

  Future<void> activate(DeviceProfile? p) async {
    await _teardown();
    _profile = p;
    stats = null;
    history.clear();
    inbox.clear();
    agentVersion = authorizedAs = laptopName = null;
    state = LinkState.idle;
    notifyListeners();
    if (p != null) await connect();
  }

  Future<void> connect() async {
    final p = _profile;
    if (p == null || _paused) return;
    final gen = ++_gen;
    state = reconnectCount > 0 && _attempt > 0
        ? LinkState.reconnecting
        : LinkState.connecting;
    notifyListeners();
    try {
      final ch = IOWebSocketChannel.connect(
        p.ws,
        customClient: pinnedHttpClient(p),
        connectTimeout: const Duration(seconds: 6),
      );
      await ch.ready;
      if (gen != _gen) {
        await ch.sink.close();
        return;
      }
      _ch = ch;
      _lastRx = DateTime.now();
      _sub = ch.stream.listen(
        (m) => _onMessage(gen, m),
        onDone: () => _onClosed(gen),
        onError: (Object e) {
          lastError = e.toString();
          _onClosed(gen);
        },
      );
      ch.sink.add(jsonEncode({'type': 'auth', 'token': p.token}));
    } catch (e) {
      if (gen != _gen) return;
      lastError = e.toString();
      _log('Connect failed: ${e.runtimeType}');
      _scheduleRetry();
    }
  }

  void _onMessage(int gen, dynamic m) {
    if (gen != _gen) return;
    _lastRx = DateTime.now();
    if (m is List<int>) {
      bytesReceived += m.length;
      final f = ScreenFrame.parse(m);
      if (f != null) _frames.add(f);
      return;
    }
    if (m is! String) return;
    bytesReceived += m.length;
    final msg = Incoming.parse(m);
    if (msg == null) return;
    switch (msg.type) {
      case 'hello':
        final r = msg.raw;
        laptopName = r['device'] as String?;
        authorizedAs = r['authorized_device'] as String?;
        agentVersion = r['agent_version'] as String?;
        modules = ((r['modules'] as Map?) ?? const {}).map(
          (k, v) => MapEntry(k as String, v as List),
        );
        state = LinkState.connected;
        connectedSince = DateTime.now();
        _attempt = 0;
        _log('Connected to $laptopName');
        _startBeat();
        call('system', 'monitor_start', {
          'interval': 2,
        }).then<void>((_) {}, onError: (Object _) {});
        _learnMacs();
        notifyListeners();
        break;
      case 'response':
        final c = _pending.remove(msg.id);
        if (c != null && !c.isCompleted) {
          c.complete(msg);
        } else if (msg.id == null && !msg.ok) {
          _log('Agent error: ${msg.errorCode}');
        }
        break;
      case 'pong':
        final t = _pingSent.remove(msg.id);
        if (t != null) {
          latencyMs = DateTime.now().difference(t).inMilliseconds;
          notifyListeners();
        }
        break;
      case 'event':
        _onEvent(msg);
        _events.add(msg);
        break;
      case 'bye':
        _log('Agent is stopping');
        break;
    }
    if (msg.type == 'response' && !msg.ok && msg.errorCode == 'auth_failed')
      _authFailed();
  }

  /// MAC addresses only come with `system.info`; remember them because the laptop is off when Wake-on-LAN is needed.
  Future<void> _learnMacs() async {
    try {
      final info = SystemStats.fromJson(await call('system', 'info'));
      final p = _profile;
      if (p != null &&
          info.macs.isNotEmpty &&
          info.macs.join() != p.macs.join()) {
        p.macs = info.macs;
        onMacsLearned?.call();
      }
    } catch (_) {}
  }

  void _onEvent(Incoming e) {
    if (e.module == 'system' && e.event == 'stats') {
      try {
        final s = SystemStats.fromJson(e.payload);
        stats = s;
        history.add(
          cpu: s.cpuPercent,
          memory: s.memory.percent,
          down: s.network.downBytesPerSec,
          up: s.network.upBytesPerSec,
          gpu: s.gpu?.percent,
        );
        notifyListeners();
      } catch (_) {}
    } else if (e.module == 'notifications' && e.event == 'new') {
      inbox.insert(0, NotificationItem.fromJson(e.payload));
      if (inbox.length > 100) inbox.removeLast();
      notifyListeners();
    }
  }

  void _authFailed() {
    state = LinkState.authFailed;
    _log('Laptop rejected this phone (revoked or expired)');
    _stopBeat();
    _failPending(
      'auth_failed',
      'This phone is no longer authorised. Pair it again.',
    );
    notifyListeners();
  }

  void _onClosed(int gen) {
    if (gen != _gen) return;
    final code = _ch?.closeCode;
    lastCloseCode = code;
    _stopBeat();
    _failPending('disconnected', 'Connection lost');
    _ch = null;
    if (code == 4401 || state == LinkState.authFailed) return _authFailed();
    if (code == 4409) {
      state = LinkState.replaced;
      _log('Another session for this phone took over');
      notifyListeners();
      return;
    }
    _log('Disconnected (code $code)');
    _scheduleRetry();
  }

  void _scheduleRetry() {
    if (_profile == null || _paused) return;
    _retry?.cancel();
    _attempt++;
    reconnectCount++;
    state = LinkState.reconnecting;
    notifyListeners();
    final secs = math.min(15, 1 << math.min(_attempt - 1, 4));
    _retry = Timer(Duration(seconds: secs), connect);
  }

  Future<void> reconnectNow() async {
    if (_profile == null || state == LinkState.authFailed) return;
    _retry?.cancel();
    await _closeChannel();
    _attempt = 0;
    await connect();
  }

  // ---------------------------------------------------------------- commands
  Future<Map<String, dynamic>> call(
    String module,
    String action, [
    Map<String, dynamic> payload = const {},
  ]) async {
    if (!isConnected || _ch == null)
      throw const LaplinkException(
        'not_connected',
        'Not connected to the laptop',
      );
    final id = 'c${++_seq}';
    final c = Completer<Incoming>();
    _pending[id] = c;
    _ch!.sink.add(jsonEncode(buildCommand(id, module, action, payload)));
    final Incoming r;
    try {
      r = await c.future.timeout(const Duration(seconds: 10));
    } on TimeoutException {
      _pending.remove(id);
      throw const LaplinkException(
        'timeout',
        'The laptop did not answer in time',
      );
    }
    if (!r.ok)
      throw LaplinkException(
        r.errorCode ?? 'error',
        r.errorMessage ?? 'Command failed',
      );
    return r.payload;
  }

  /// Fire-and-forget for high-rate input (mouse). Errors are reported by the agent but not awaited.
  void fire(String module, String action, Map<String, dynamic> payload) {
    if (!isConnected || _ch == null) return;
    _ch!.sink.add(
      jsonEncode(buildCommand('', module, action, payload, ack: false)),
    );
  }

  void _failPending(String code, String msg) {
    for (final c in _pending.values) {
      if (!c.isCompleted) c.completeError(LaplinkException(code, msg));
    }
    _pending.clear();
  }

  // ---------------------------------------------------------------- heartbeat
  void _startBeat() {
    _stopBeat();
    _beat = Timer.periodic(const Duration(seconds: 10), (_) {
      if (_ch == null) return;
      if (DateTime.now().difference(_lastRx) > const Duration(seconds: 25)) {
        _log('No data for 25 s, reconnecting');
        reconnectNow();
        return;
      }
      final id = 'p${++_seq}';
      _pingSent[id] = DateTime.now();
      _ch!.sink.add(jsonEncode({'type': 'ping', 'id': id}));
    });
  }

  void _stopBeat() {
    _beat?.cancel();
    _beat = null;
  }

  // ---------------------------------------------------------------- lifecycle
  Future<void> _closeChannel() async {
    _gen++; // invalidates callbacks from the old channel
    _stopBeat();
    await _sub?.cancel();
    _sub = null;
    try {
      await _ch?.sink.close(1000);
    } catch (_) {}
    _ch = null;
    _failPending('disconnected', 'Connection closed');
  }

  Future<void> _teardown() async {
    _retry?.cancel();
    await _closeChannel();
    connectedSince = null;
  }

  Future<void> disconnect() async {
    await _teardown();
    state = LinkState.idle;
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused && !_keepAliveInBackground) {
      _paused = true;
      _teardown().then((_) {
        if (_profile != null) state = LinkState.idle;
        notifyListeners();
      });
    } else if (s == AppLifecycleState.resumed && _paused) {
      _paused = false;
      if (_profile != null && state != LinkState.authFailed) connect();
    }
  }
}
