import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:path_provider/path_provider.dart';

import '../models/device_profile.dart';
import '../networking/pinned_http.dart';

enum TransferStatus { running, done, failed, cancelled }

class Transfer extends ChangeNotifier {
  final String name;
  final bool upload;
  int done = 0;
  int? total;
  TransferStatus status = TransferStatus.running;
  String? error, savedPath;
  IOClient? _client;
  bool _cancelled = false;
  Transfer(this.name, this.upload);

  void tick() => notifyListeners();
  double? get fraction =>
      total == null || total == 0 ? null : (done / total!).clamp(0.0, 1.0);
  void cancel() {
    _cancelled = true;
    _client?.close(); // aborts the in-flight request
  }

  void _set(TransferStatus s, [String? err]) {
    status = s;
    error = err;
    notifyListeners();
  }
}

/// Downloads to the app's documents folder; uploads stream from the picked file. Both can be cancelled and report progress.
class TransferService extends ChangeNotifier {
  TransferService._();
  static final TransferService instance = TransferService._();
  final List<Transfer> transfers = [];

  Future<Transfer> download(DeviceProfile p, String vpath, String name) async {
    final t = Transfer(name, false);
    transfers.insert(0, t);
    notifyListeners();
    unawaited(_download(p, vpath, t));
    return t;
  }

  Future<void> _download(DeviceProfile p, String vpath, Transfer t) async {
    final c = IOClient(pinnedHttpClient(p));
    t._client = c;
    IOSink? sink;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final out = Directory('${dir.path}/LAPLINK')..createSync(recursive: true);
      var path = '${out.path}/${t.name}';
      for (var i = 1; File(path).existsSync(); i++) {
        path = '${out.path}/${i}_${t.name}';
      }
      final req = http.Request(
        'GET',
        p.http('/files/download', {'path': vpath}),
      )..headers['Authorization'] = 'Bearer ${p.token}';
      final r = await c.send(req).timeout(const Duration(seconds: 15));
      if (r.statusCode != 200)
        throw 'The laptop refused the download (${r.statusCode})';
      t.total = r.contentLength;
      sink = File(path).openWrite();
      await for (final chunk in r.stream) {
        if (t._cancelled) throw 'cancelled';
        sink.add(chunk);
        t.done += chunk.length;
        t.tick();
      }
      await sink.close();
      sink = null;
      if (t.total != null && t.done != t.total)
        throw 'Transfer ended early (${t.done}/${t.total} bytes)';
      t.savedPath = path;
      t._set(TransferStatus.done);
    } catch (e) {
      try {
        await sink?.close();
      } catch (_) {}
      t._set(
        t._cancelled ? TransferStatus.cancelled : TransferStatus.failed,
        t._cancelled ? null : '$e',
      );
    } finally {
      c.close();
      notifyListeners();
    }
  }

  Future<Transfer> upload(
    DeviceProfile p,
    String destVpath,
    File file, {
    bool overwrite = false,
  }) async {
    final t = Transfer(file.uri.pathSegments.last, true);
    transfers.insert(0, t);
    notifyListeners();
    unawaited(_upload(p, destVpath, file, t, overwrite));
    return t;
  }

  Future<void> _upload(
    DeviceProfile p,
    String destVpath,
    File file,
    Transfer t,
    bool overwrite,
  ) async {
    final c = IOClient(pinnedHttpClient(p));
    t._client = c;
    try {
      final len = await file.length();
      t.total = len;
      final req =
          http.StreamedRequest(
              'PUT',
              p.http('/files/upload', {
                'path': destVpath,
                'total': '$len',
                if (overwrite) 'overwrite': 'true',
              }),
            )
            ..headers['Authorization'] = 'Bearer ${p.token}'
            ..contentLength = len;
      final fut = c.send(req);
      await for (final chunk in file.openRead()) {
        if (t._cancelled) throw 'cancelled';
        req.sink.add(chunk);
        t.done += chunk.length;
        t.tick();
      }
      await req.sink.close();
      final r = await fut.timeout(const Duration(seconds: 30));
      if (r.statusCode == 200) {
        t._set(TransferStatus.done);
      } else {
        final body = await r.stream.bytesToString();
        throw r.statusCode == 409
            ? 'A file with that name already exists'
            : (r.statusCode == 413
                  ? 'File is too large for the laptop limit'
                  : 'Upload failed (${r.statusCode}) $body');
      }
    } catch (e) {
      t._set(
        t._cancelled ? TransferStatus.cancelled : TransferStatus.failed,
        t._cancelled ? null : '$e',
      );
    } finally {
      c.close();
      notifyListeners();
    }
  }
}
