import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/io_client.dart';

import '../models/device_profile.dart';

String certFingerprint(X509Certificate c) => sha256.convert(c.der).toString();

/// HttpClient that accepts the laptop's self-signed certificate ONLY if its SHA-256 fingerprint equals the one pinned
/// at pairing. Any other certificate (including a valid public one) is rejected: this is pinning, not "ignore errors".
HttpClient pinnedHttpClient(
  DeviceProfile p, {
  Duration connectTimeout = const Duration(seconds: 6),
}) {
  final c = HttpClient()..connectionTimeout = connectTimeout;
  if (p.tls) {
    c.badCertificateCallback = (cert, host, port) =>
        p.fingerprint.isNotEmpty && certFingerprint(cert) == p.fingerprint;
  }
  return c;
}

IOClient pinnedClient(DeviceProfile p) => IOClient(pinnedHttpClient(p));

/// First contact without a QR code: fetches the certificate the laptop presents so the user can compare its short code
/// with the one printed on the laptop. Nothing sensitive is sent on this connection.
Future<String?> probeFingerprint(String host, int port) async {
  try {
    final s = await SecureSocket.connect(
      host,
      port,
      onBadCertificate: (_) => true,
      timeout: const Duration(seconds: 5),
    );
    final fp = s.peerCertificate == null
        ? null
        : certFingerprint(s.peerCertificate!);
    await s.close();
    return fp;
  } catch (_) {
    return null;
  }
}
