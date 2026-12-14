import 'dart:convert';

import 'package:http/io_client.dart';

import '../models/device_profile.dart';
import 'pinned_http.dart';
import 'protocol.dart';

class PairingService {
  /// Pairs with a laptop. For TLS the connection is pinned to [fingerprint] (from the QR code, or confirmed by the user).
  Future<DeviceProfile> pair({
    required String host,
    required int port,
    required bool tls,
    required String fingerprint,
    required String pin,
    required String phoneName,
  }) async {
    final probe = DeviceProfile(
      agentId: '',
      name: host,
      host: host,
      port: port,
      tls: tls,
      fingerprint: fingerprint,
      token: '',
      deviceId: '',
    );
    final client = IOClient(pinnedHttpClient(probe));
    try {
      final r = await client
          .post(
            probe.http('/pair'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'pin': pin, 'device_name': phoneName}),
          )
          .timeout(const Duration(seconds: 10));
      final body = r.body.isEmpty
          ? <String, dynamic>{}
          : (jsonDecode(r.body) as Map).cast<String, dynamic>();
      if (r.statusCode != 200) {
        throw LaplinkException(
          (body['code'] ?? 'pair_failed') as String,
          (body['detail'] ?? 'Pairing failed (${r.statusCode})') as String,
        );
      }
      if (tls &&
          body['fingerprint'] != null &&
          (body['fingerprint'] as String).toLowerCase() !=
              fingerprint.toLowerCase()) {
        throw const LaplinkException(
          'fingerprint_mismatch',
          'The laptop presented a different certificate than expected. Pairing cancelled.',
        );
      }
      return DeviceProfile(
        agentId: (body['agent_id'] ?? host) as String,
        name: (body['hostname'] ?? host) as String,
        host: host,
        port: port,
        tls: tls,
        fingerprint: fingerprint,
        token: body['access_token'] as String,
        deviceId: (body['device_id'] ?? '') as String,
      );
    } on LaplinkException {
      rethrow;
    } catch (e) {
      throw LaplinkException(
        'network',
        'Could not reach the laptop at $host:$port. Check Wi-Fi and the agent. ($e)',
      );
    } finally {
      client.close();
    }
  }
}
