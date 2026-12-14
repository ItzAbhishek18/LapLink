import 'dart:convert';

import 'package:http/http.dart' as http;

import 'laplink_storage_service.dart';

/// Unauthenticated HTTP health check against the configured agent address.
class LaplinkService {
  final LaplinkStorageService _storage = LaplinkStorageService();

  Future<Map<String, dynamic>> getHealth({String? baseUrl}) async {
    final String url = baseUrl ?? await _storage.getBaseUrl();
    try {
      final response = await http
          .get(Uri.parse('$url/health'))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      throw Exception('Server returned: ${response.statusCode}');
    } catch (e) {
      throw Exception('LAPLINK connection failed: $e');
    }
  }
}
