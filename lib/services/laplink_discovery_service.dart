import 'dart:async';
import 'dart:convert';
import 'dart:io';

class DiscoveredLaptop {
  final String name;
  final String host;
  final int port;
  const DiscoveredLaptop(this.name, this.host, this.port);
}

/// Finds agents on the local network with a UDP broadcast (port 8766).
/// Not every router forwards broadcasts, so manual IP entry always remains available.
class LaplinkDiscoveryService {
  static const int discoveryPort = 8766;

  Future<List<DiscoveredLaptop>> scan({Duration timeout = const Duration(seconds: 3)}) async {
    final Map<String, DiscoveredLaptop> found = {};
    RawDatagramSocket? socket;
    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket.broadcastEnabled = true;
      final sub = socket.listen((event) {
        if (event != RawSocketEvent.read) return;
        final Datagram? d = socket?.receive();
        if (d == null) return;
        try {
          final j = jsonDecode(utf8.decode(d.data)) as Map<String, dynamic>;
          if (j['app'] == 'LAPLINK') {
            found[d.address.address] = DiscoveredLaptop(
              (j['name'] ?? 'Windows laptop') as String,
              d.address.address,
              (j['port'] as num?)?.toInt() ?? 8765,
            );
          }
        } catch (_) {}
      });
      final List<int> probe = utf8.encode('LAPLINK_DISCOVER');
      socket.send(probe, InternetAddress('255.255.255.255'), discoveryPort);
      await Future<void>.delayed(timeout);
      await sub.cancel();
    } on SocketException {
      // Broadcast blocked or no network: caller falls back to manual entry.
    } finally {
      socket?.close();
    }
    return found.values.toList();
  }
}
