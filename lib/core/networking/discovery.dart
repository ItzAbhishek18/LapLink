import 'dart:async';
import 'dart:convert';
import 'dart:io';

class FoundLaptop {
  final String name, host, id;
  final int port;
  final bool tls;
  const FoundLaptop(this.name, this.host, this.port, this.id, this.tls);
}

/// Finds agents on the local network via a UDP broadcast (answers contain no secrets).
Future<List<FoundLaptop>> discoverLaptops({
  int port = 8766,
  Duration wait = const Duration(seconds: 2),
}) async {
  final found = <String, FoundLaptop>{};
  RawDatagramSocket? s;
  try {
    s = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    s.broadcastEnabled = true;
    final sub = s.listen((e) {
      if (e == RawSocketEvent.read) {
        final d = s!.receive();
        if (d == null) return;
        try {
          final j = (jsonDecode(utf8.decode(d.data)) as Map)
              .cast<String, dynamic>();
          if (j['app'] == 'LAPLINK') {
            found[d.address.address] = FoundLaptop(
              (j['name'] ?? d.address.address) as String,
              d.address.address,
              (j['port'] as num).toInt(),
              (j['id'] ?? '') as String,
              j['tls'] == true,
            );
          }
        } catch (_) {}
      }
    });
    s.send(
      utf8.encode('LAPLINK_DISCOVER'),
      InternetAddress('255.255.255.255'),
      port,
    );
    await Future<void>.delayed(wait);
    await sub.cancel();
  } catch (_) {
    // discovery is a convenience; failing silently just means the user types the address
  } finally {
    s?.close();
  }
  return found.values.toList();
}

/// Wake-on-LAN magic packet (sent by the phone, because the laptop is off). Returns false for a malformed MAC.
Future<bool> sendWakeOnLan(String mac) async {
  final hex = mac.replaceAll(RegExp(r'[:\-]'), '');
  if (!RegExp(r'^[0-9A-Fa-f]{12}$').hasMatch(hex)) return false;
  final m = [
    for (var i = 0; i < 12; i += 2)
      int.parse(hex.substring(i, i + 2), radix: 16),
  ];
  final packet = <int>[
    ...List.filled(6, 0xFF),
    for (var i = 0; i < 16; i++) ...m,
  ];
  final s = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  s.broadcastEnabled = true;
  s.send(packet, InternetAddress('255.255.255.255'), 9);
  s.send(packet, InternetAddress('255.255.255.255'), 7);
  s.close();
  return true;
}
