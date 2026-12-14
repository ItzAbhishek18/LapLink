import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'laplink_storage_service.dart';

class TransferException implements Exception {
  final String message;
  const TransferException(this.message);
  @override
  String toString() => message;
}

/// Resumable HTTP download from the agent (Bearer-authenticated, Range requests).
class LaplinkFileService {
  final LaplinkStorageService _storage = LaplinkStorageService();

  Future<Directory> _downloadDir() async {
    Directory? base;
    try {
      base = await getExternalStorageDirectory();
    } catch (_) {}
    base ??= await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/LAPLINK');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// Downloads [virtualPath] and returns the saved file path.
  /// An interrupted download leaves a `.part` file; calling again resumes it.
  Future<String> download(String virtualPath, {required void Function(int received, int total) onProgress}) async {
    final token = await _storage.getAccessToken();
    if (token == null) throw const TransferException('Not paired');
    final base = await _storage.getBaseUrl();
    final dir = await _downloadDir();
    final name = virtualPath.split('/').last;
    final target = File('${dir.path}/$name');
    final part = File('${dir.path}/$name.part');
    final int existing = await part.exists() ? await part.length() : 0;

    final client = http.Client();
    try {
      final req = http.Request('GET', Uri.parse('$base/files/download').replace(queryParameters: {'path': virtualPath}));
      req.headers['Authorization'] = 'Bearer $token';
      if (existing > 0) req.headers['Range'] = 'bytes=$existing-';
      final resp = await client.send(req).timeout(const Duration(seconds: 15));
      if (resp.statusCode == 401) throw const TransferException('Not authorised – pair the phone again');
      if (resp.statusCode == 403) throw const TransferException('Access to this file is not permitted');
      if (resp.statusCode == 404) throw const TransferException('File no longer exists');
      if (resp.statusCode != 200 && resp.statusCode != 206) {
        throw TransferException('Download failed (HTTP ${resp.statusCode})');
      }
      final bool resumed = resp.statusCode == 206 && existing > 0;
      final int offset = resumed ? existing : 0;
      final int total = offset + (resp.contentLength ?? 0);
      final sink = part.openWrite(mode: resumed ? FileMode.append : FileMode.write);
      int received = offset;
      try {
        await for (final chunk in resp.stream) {
          sink.add(chunk);
          received += chunk.length;
          onProgress(received, total);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      if (total > 0 && received < total) {
        throw const TransferException('Connection interrupted – tap download again to resume');
      }
      if (await target.exists()) await target.delete();
      await part.rename(target.path);
      return target.path;
    } on TimeoutException {
      throw const TransferException('The laptop did not respond in time');
    } on SocketException {
      throw const TransferException('Connection interrupted – tap download again to resume');
    } on http.ClientException {
      throw const TransferException('Connection interrupted – tap download again to resume');
    } on FileSystemException catch (e) {
      throw TransferException('Cannot write file: ${e.message}');
    } finally {
      client.close();
    }
  }
}
