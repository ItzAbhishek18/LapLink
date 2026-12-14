import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'laplink_storage_service.dart';

class PairingException implements Exception {
  final String code;
  final String message;
  const PairingException(this.code, this.message);
  @override
  String toString() => message;
}

class LaplinkPairingService {
  final LaplinkStorageService _storage = LaplinkStorageService();

  /// Pairs with the agent at [host]:[port] and stores the credentials securely.
  /// The address is saved only after the pairing succeeds.
  Future<Map<String, dynamic>> pair({
    required String pin,
    required String deviceName,
    required String host,
    required int port,
  }) async {
    final Uri uri = Uri.parse('http://$host:$port/pair');
    http.Response response;
    try {
      response = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'pin': pin, 'device_name': deviceName}),
          )
          .timeout(const Duration(seconds: 10));
    } on TimeoutException {
      throw PairingException('unreachable', 'No response from $host:$port. Is the agent running and on the same Wi-Fi?');
    } on SocketException {
      throw PairingException('unreachable', 'Cannot reach $host:$port. Check the IP address and that the agent is running.');
    } on http.ClientException {
      throw PairingException('unreachable', 'Cannot reach $host:$port.');
    }

    Map<String, dynamic> data = {};
    try {
      data = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {}

    if (response.statusCode == 200 && data['paired'] == true) {
      await _storage.saveServer(host, port);
      await _storage.saveCredentials(
        accessToken: data['access_token'] as String,
        deviceId: data['device_id'] as String,
        deviceName: data['device_name'] as String,
      );
      final String? laptop = data['hostname'] as String?;
      if (laptop != null) await _storage.saveLaptopName(laptop);
      return data;
    }

    final String code = (data['code'] ?? 'failed').toString();
    String message = (data['detail'] is String) ? data['detail'] as String : 'Pairing failed';
    if (code == 'pin_expired') {
      message = 'This PIN has expired. On the laptop run:  python -m laplink_agent pin';
    } else if (code == 'rate_limited') {
      message = 'Too many wrong attempts. Wait a few minutes and try again.';
    } else if (code == 'pin_invalid') {
      message = 'Incorrect PIN. Check the number shown on the laptop.';
    }
    throw PairingException(code, message);
  }
}
