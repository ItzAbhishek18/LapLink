/// Parsed `laplink://pair?...` link from the laptop's QR code.
class PairLink {
  final String host, pin, agentId, name, fingerprint;
  final int port;
  final bool tls;
  const PairLink(
    this.host,
    this.port,
    this.pin,
    this.agentId,
    this.name,
    this.tls,
    this.fingerprint,
  );

  /// Returns null for anything that is not a complete, well-formed pairing link.
  static PairLink? parse(String text) {
    final Uri u;
    try {
      u = Uri.parse(text.trim());
    } catch (_) {
      return null;
    }
    if (u.scheme != 'laplink' || u.host != 'pair') return null;
    final q = u.queryParameters;
    final port = int.tryParse(q['port'] ?? '');
    final pin = q['pin'] ?? '';
    final host = q['host'] ?? '';
    final fp = (q['fp'] ?? '').toLowerCase();
    final tls = q['tls'] == '1';
    if (port == null ||
        port < 1 ||
        port > 65535 ||
        !RegExp(r'^\d{6}$').hasMatch(pin) ||
        host.isEmpty)
      return null;
    if (!RegExp(r'^[0-9A-Za-z.\-:]+$').hasMatch(host)) return null;
    if (tls && !RegExp(r'^[0-9a-f]{64}$').hasMatch(fp))
      return null; // a TLS link must carry the certificate fingerprint
    return PairLink(host, port, pin, q['id'] ?? '', q['name'] ?? host, tls, fp);
  }
}
