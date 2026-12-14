import 'dart:convert';

/// Error reported by the laptop (or by the connection layer) for a command.
class LaplinkException implements Exception {
  final String code;
  final String message;
  const LaplinkException(this.code, this.message);
  @override
  String toString() => message;
}

/// One decoded message from the agent (protocol 2).
class Incoming {
  final String type; // hello | response | event | pong | bye | unknown
  final String? id;
  final bool ok;
  final Map<String, dynamic> payload;
  final String? errorCode;
  final String? errorMessage;
  final String? module;
  final String? event;
  final Map<String, dynamic> raw;

  const Incoming(
    this.type,
    this.raw, {
    this.id,
    this.ok = true,
    this.payload = const {},
    this.errorCode,
    this.errorMessage,
    this.module,
    this.event,
  });

  static Incoming? parse(String text) {
    final dynamic j;
    try {
      j = jsonDecode(text);
    } catch (_) {
      return null;
    }
    if (j is! Map) return null;
    final m = j.cast<String, dynamic>();
    final type = (m['type'] ?? '') as String;
    final payload = m['payload'] is Map
        ? (m['payload'] as Map).cast<String, dynamic>()
        : <String, dynamic>{};
    switch (type) {
      case 'response':
        final failed = m['status'] == 'error';
        final err = m['error'] is Map
            ? (m['error'] as Map).cast<String, dynamic>()
            : const <String, dynamic>{};
        return Incoming(
          type,
          m,
          id: m['id'] as String?,
          ok: !failed,
          payload: payload,
          errorCode: failed ? (err['code'] ?? 'error') as String : null,
          errorMessage: failed
              ? (err['message'] ?? 'Command failed') as String
              : null,
        );
      case 'event':
        return Incoming(
          type,
          m,
          module: m['module'] as String?,
          event: m['event'] as String?,
          payload: payload,
        );
      case 'hello':
      case 'pong':
      case 'bye':
        return Incoming(type, m, id: m['id'] as String?, payload: m);
      default:
        return Incoming('unknown', m);
    }
  }
}

/// Builds a protocol-2 command envelope.
Map<String, dynamic> buildCommand(
  String id,
  String module,
  String action,
  Map<String, dynamic> payload, {
  bool ack = true,
  int? nowMs,
}) {
  return {
    if (id.isNotEmpty) 'id': id, // fire-and-forget commands carry no id
    'type': 'command',
    'module': module,
    'action': action,
    'payload': payload,
    'timestamp': nowMs ?? DateTime.now().millisecondsSinceEpoch,
    if (!ack) 'ack': false,
  };
}

/// Strips the 5-byte frame header (kind u8, width u16, height u16) from a screen frame.
class ScreenFrame {
  final int width;
  final int height;
  final List<int> jpeg;
  const ScreenFrame(this.width, this.height, this.jpeg);

  static ScreenFrame? parse(List<int> bytes) {
    if (bytes.length < 7 || bytes[0] != 1) return null;
    return ScreenFrame(
      (bytes[1] << 8) | bytes[2],
      (bytes[3] << 8) | bytes[4],
      bytes.sublist(5),
    );
  }
}
