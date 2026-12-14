import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

import '../core/metric_history.dart';
import '../core/protocol_utils.dart';
import '../models/system_stats.dart';
import 'laplink_storage_service.dart';

enum LinkState {
  unpaired,
  disconnected,
  connecting,
  connected,
  reconnecting,
  authFailed,
}

class LaplinkException implements Exception {
  final String code;
  final String message;
  const LaplinkException(this.code, this.message);
  @override
  String toString() => message;
}

/// The single, central connection to the Windows agent.
///
/// * exactly one WebSocket at a time (guarded by [_generation])
/// * authenticates first, then heartbeats every 15 s and drops a silent link after 8 s
/// * reconnects with exponential backoff (1,2,4,8,16,30 s)
/// * releases the socket while the app is in the background, reconnects on resume
/// * UI listens through [ChangeNotifier]; screens never open their own sockets
class LaplinkWebSocketService extends ChangeNotifier
    with WidgetsBindingObserver {
  LaplinkWebSocketService._();
  static final LaplinkWebSocketService instance = LaplinkWebSocketService._();

  final LaplinkStorageService _storage = LaplinkStorageService();

  // ---- public state ------------------------------------------------------
  LinkState state = LinkState.disconnected;
  String? errorMessage;
  String? laptopName;
  String? authorizedDevice;
  SystemStats? stats;
  final MetricHistory history = MetricHistory(); // this session only, never persisted
  String? agentVersion;
  int? latencyMs;
  DateTime? lastConnected;

  bool get isConnected => state == LinkState.connected;

  final StreamController<Uint8List> _frames =
      StreamController<Uint8List>.broadcast();
  Stream<Uint8List> get frames => _frames.stream;

  // ---- internals -----------------------------------------------------------
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _heartbeat;
  Timer? _pongTimeout;
  Timer? _retry;
  Timer? _handshakeTimeout;
  int _generation = 0;
  int _attempt = 0;
  int _reqCounter = 0;
  bool _wantConnected = false;
  bool _observing = false;
  bool _backgrounded = false;
  DateTime? _pingSent;
  final Map<String, Completer<Map<String, dynamic>>> _pending = {};

  // ---- lifecycle -------------------------------------------------------------
  /// Call once at start-up (and again after pairing).
  Future<void> start() async {
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
    laptopName = await _storage.getLaptopName();
    lastConnected = await _storage.getLastConnected();
    if (!await _storage.isPaired()) {
      _teardown();
      _setState(LinkState.unpaired);
      return;
    }
    _wantConnected = true;
    _attempt = 0;
    await _connect();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused) {
      // Android may kill background sockets anyway; close cleanly instead.
      if (_wantConnected && state != LinkState.unpaired) {
        _backgrounded = true;
        _retry?.cancel();
        _teardown();
        _setState(LinkState.disconnected);
      }
    } else if (s == AppLifecycleState.resumed && _backgrounded) {
      _backgrounded = false;
      if (_wantConnected) reconnectNow();
    }
  }

  Future<void> reconnectNow() async {
    _retry?.cancel();
    _attempt = 0;
    _wantConnected = await _storage.isPaired();
    if (!_wantConnected) {
      _setState(LinkState.unpaired);
      return;
    }
    _teardown();
    await _connect();
  }

  Future<void> disconnect() async {
    _wantConnected = false;
    _retry?.cancel();
    _teardown();
    if (state != LinkState.unpaired) _setState(LinkState.disconnected);
  }

  /// Revokes this phone on the laptop (best effort), then forgets the credentials.
  Future<void> unpair() async {
    final token = await _storage.getAccessToken();
    final base = await _storage.getBaseUrl();
    _wantConnected = false;
    _retry?.cancel();
    _teardown();
    if (token != null) {
      try {
        await http
            .post(
              Uri.parse('$base/unpair'),
              headers: {'Authorization': 'Bearer $token'},
            )
            .timeout(const Duration(seconds: 5));
      } catch (_) {
        // Laptop unreachable: the local credentials are still removed. The laptop can
        // revoke the device with:  python -m laplink_agent revoke <id>
      }
    }
    await _storage.clearCredentials();
    stats = null;
    history.clear();
    agentVersion = null;
    latencyMs = null;
    authorizedDevice = null;
    laptopName = null;
    lastConnected = null;
    _setState(LinkState.unpaired);
  }

  // ---- connecting ------------------------------------------------------------
  Future<void> _connect() async {
    final int gen = ++_generation;
    _setState(
      _attempt == 0 ? LinkState.connecting : LinkState.reconnecting,
      notifyOnly: true,
    );
    notifyListeners();
    final token = await _storage.getAccessToken();
    final String base = await _storage.getBaseUrl();
    if (gen != _generation) return; // superseded while reading storage
    if (token == null || token.isEmpty) {
      _setState(LinkState.unpaired);
      return;
    }
    final Uri uri = Uri.parse(
      '${base.replaceFirst(RegExp(r'^http'), 'ws')}/ws',
    );
    try {
      final channel = WebSocketChannel.connect(uri);
      await channel.ready.timeout(const Duration(seconds: 6));
      if (gen != _generation) {
        channel.sink.close();
        return;
      }
      _channel = channel;
      _sub = channel.stream.listen(
        (dynamic m) => _onData(gen, m),
        onDone: () => _onClosed(gen),
        onError: (Object e) => _onClosed(gen),
        cancelOnError: true,
      );
      channel.sink.add(jsonEncode({'type': 'auth', 'token': token}));
      _handshakeTimeout?.cancel();
      _handshakeTimeout = Timer(const Duration(seconds: 6), () {
        if (gen == _generation && !isConnected)
          _failAndRetry('Handshake timed out');
      });
    } catch (e) {
      if (gen != _generation) return;
      _failAndRetry('Cannot reach laptop');
    }
  }

  void _failAndRetry(String message) {
    errorMessage = message;
    _teardown();
    _scheduleRetry();
  }

  Future<void> _scheduleRetry() async {
    if (!_wantConnected || _backgrounded) {
      _setState(LinkState.disconnected);
      return;
    }
    if (!await _storage.getAutoReconnect()) {
      _setState(LinkState.disconnected);
      return;
    }
    final delay = Duration(seconds: backoffSeconds(_attempt));
    _attempt++;
    _setState(LinkState.reconnecting);
    _retry?.cancel();
    _retry = Timer(delay, () {
      if (_wantConnected) _connect();
    });
  }

  // ---- incoming ---------------------------------------------------------------
  void _onData(int gen, dynamic message) {
    if (gen != _generation) return;
    if (message is List<int>) {
      _frames.add(message is Uint8List ? message : Uint8List.fromList(message));
      return;
    }
    Map<String, dynamic> m;
    try {
      m = jsonDecode(message.toString()) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final String? type = m['type'] as String?;
    final String? rid = m['request_id'] as String?;

    if (type == 'connection' && m['status'] == 'connected') {
      _handshakeTimeout?.cancel();
      _attempt = 0;
      errorMessage = null;
      authorizedDevice = m['authorized_device'] as String?;
      agentVersion = m['agent_version'] as String?;
      laptopName = (m['device'] as String?) ?? laptopName;
      lastConnected = DateTime.now();
      _storage.saveLastConnected(lastConnected!);
      if (laptopName != null) _storage.saveLaptopName(laptopName!);
      _setState(LinkState.connected);
      _startHeartbeat(gen);
      // Live system statistics for the dashboard / monitor screen.
      request('monitor.start', {
        'interval': 2,
      }).catchError((_) => <String, dynamic>{});
      return;
    }
    if (type == 'pong') {
      _pongTimeout?.cancel();
      if (_pingSent != null) {
        latencyMs = DateTime.now().difference(_pingSent!).inMilliseconds;
        notifyListeners();
      }
      return;
    }
    if (type == 'event') {
      if (m['event'] == 'system.stats') {
        try {
          final st = SystemStats.fromJson(m['payload'] as Map<String, dynamic>);
          stats = st;
          history.add(
            cpu: st.cpuPercent,
            memory: st.memPercent,
            netDownBytesPerSec: st.downBytesPerSec,
            netUpBytesPerSec: st.upBytesPerSec,
            gpu: st.gpu?.percent,
          );
          notifyListeners();
        } catch (_) {}
      }
      return;
    }
    if (type == 'error' && rid == null) {
      final code = (m['error'] as Map?)?['code'];
      if (code == 'auth_failed') {
        _wantConnected = false;
        errorMessage = 'This phone is no longer authorised. Pair it again.';
        _teardown();
        _setState(LinkState.authFailed);
      }
      return;
    }
    if ((type == 'ack' || type == 'error') && rid != null) {
      final c = _pending.remove(rid);
      if (c == null || c.isCompleted) return;
      if (type == 'ack') {
        c.complete(
          (m['payload'] as Map?)?.cast<String, dynamic>() ??
              <String, dynamic>{},
        );
      } else {
        final e = (m['error'] as Map?) ?? const {};
        c.completeError(
          LaplinkException(
            '${e['code'] ?? 'error'}',
            '${e['message'] ?? 'Request failed'}',
          ),
        );
      }
    }
  }

  void _onClosed(int gen) {
    if (gen != _generation) return;
    final int? code = _channel?.closeCode;
    _teardown();
    if (code == 4401) {
      _wantConnected = false;
      errorMessage = 'This phone is no longer authorised. Pair it again.';
      _setState(LinkState.authFailed);
    } else if (code == 4409) {
      _wantConnected = false;
      errorMessage = 'Another LAPLINK session took over this connection.';
      _setState(LinkState.disconnected);
    } else {
      _scheduleRetry();
    }
  }

  // ---- heartbeat ----------------------------------------------------------------
  void _startHeartbeat(int gen) {
    _heartbeat?.cancel();
    _heartbeat = Timer.periodic(const Duration(seconds: 15), (_) {
      if (gen != _generation || !isConnected) return;
      _pingSent = DateTime.now();
      _send({'type': 'ping', 'request_id': 'hb'});
      _pongTimeout?.cancel();
      _pongTimeout = Timer(const Duration(seconds: 8), () {
        if (gen == _generation && isConnected) {
          errorMessage = 'Connection lost';
          _teardown();
          _scheduleRetry();
        }
      });
    });
    // First measurement straight away so latency shows up quickly.
    _pingSent = DateTime.now();
    _send({'type': 'ping', 'request_id': 'hb'});
  }

  // ---- sending --------------------------------------------------------------------
  void _send(Map<String, dynamic> msg) {
    try {
      _channel?.sink.add(jsonEncode(msg));
    } catch (_) {}
  }

  /// Sends a command and waits for the agent's acknowledgement (matched by request_id).
  Future<Map<String, dynamic>> request(
    String action, [
    Map<String, dynamic> payload = const {},
    Duration timeout = const Duration(seconds: 8),
  ]) {
    if (!isConnected) {
      return Future.error(
        const LaplinkException('not_connected', 'Not connected to the laptop'),
      );
    }
    final String rid = 'r${++_reqCounter}';
    final c = Completer<Map<String, dynamic>>();
    _pending[rid] = c;
    _send({
      'type': 'cmd',
      'request_id': rid,
      'action': action,
      'payload': payload,
    });
    return c.future.timeout(
      timeout,
      onTimeout: () {
        _pending.remove(rid);
        throw const LaplinkException(
          'timeout',
          'The laptop did not respond in time',
        );
      },
    );
  }

  /// Fire-and-forget command (no acknowledgement) for high-rate input such as mouse movement.
  void fire(String action, [Map<String, dynamic> payload = const {}]) {
    if (!isConnected) return;
    _send({'type': 'cmd', 'action': action, 'payload': payload});
  }

  // ---- cleanup ------------------------------------------------------------------
  void _teardown() {
    _generation++; // invalidates every callback of the old socket
    _heartbeat?.cancel();
    _pongTimeout?.cancel();
    _handshakeTimeout?.cancel();
    _sub?.cancel();
    _sub = null;
    try {
      _channel?.sink.close();
    } catch (_) {}
    _channel = null;
    for (final c in _pending.values) {
      if (!c.isCompleted) {
        c.completeError(
          const LaplinkException('disconnected', 'Connection closed'),
        );
      }
    }
    _pending.clear();
  }

  void _setState(LinkState s, {bool notifyOnly = false}) {
    state = s;
    if (!notifyOnly) notifyListeners();
  }
}
