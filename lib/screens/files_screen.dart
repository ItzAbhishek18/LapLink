import 'package:flutter/material.dart';

import '../models/system_stats.dart';
import '../services/laplink_file_service.dart';
import '../services/laplink_websocket_service.dart';
import '../theme/app_theme.dart';
import '../wigets/confirm_dialog.dart';

/// Browses only the folders the laptop owner has allowed (see config.json on the laptop).
class FilesScreen extends StatefulWidget {
  const FilesScreen({super.key});
  @override
  State<FilesScreen> createState() => _FilesScreenState();
}

class _FilesScreenState extends State<FilesScreen> {
  final link = LaplinkWebSocketService.instance;
  final _files = LaplinkFileService();
  String _path = '';
  bool _writable = false;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _entries = [];

  @override
  void initState() {
    super.initState();
    _load('');
  }

  Future<void> _load(String path) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await link.request('files.list', {'path': path});
      if (!mounted) return;
      setState(() {
        _path = (r['path'] as String?) ?? path;
        _writable = path.isEmpty ? false : (r['writable'] as bool? ?? false);
        _entries = ((r['entries'] as List?) ?? const []).cast<Map<String, dynamic>>();
        _loading = false;
      });
    } on LaplinkException catch (e) {
      if (mounted) setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  String _join(String name) => _path.isEmpty ? name : '$_path/$name';

  void _up() {
    if (_path.isEmpty) return;
    final i = _path.lastIndexOf('/');
    _load(i < 0 ? '' : _path.substring(0, i));
  }

  Future<void> _download(String vpath) async {
    final ValueNotifier<double?> progress = ValueNotifier<double?>(0);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: const Text('Downloading'),
        content: ValueListenableBuilder<double?>(
          valueListenable: progress,
          builder: (_, v, __) => Column(mainAxisSize: MainAxisSize.min, children: [
            LinearProgressIndicator(value: v),
            const SizedBox(height: 8),
            Text(v == null ? '' : '${(v * 100).round()}%'),
          ]),
        ),
      ),
    );
    String? saved;
    String? err;
    try {
      saved = await _files.download(vpath, onProgress: (r, t) => progress.value = t > 0 ? r / t : null);
    } on TransferException catch (e) {
      err = e.message;
    } catch (e) {
      err = 'Download failed: $e';
    }
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    showMessage(context, err ?? 'Saved to $saved');
    progress.dispose();
  }

  Future<void> _rename(String name) async {
    final c = TextEditingController(text: name);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename'),
        content: TextField(controller: c, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Rename')),
        ],
      ),
    );
    c.dispose();
    if (newName == null || newName.isEmpty || newName == name) return;
    try {
      await link.request('files.rename', {'path': _join(name), 'new_name': newName});
      await _load(_path);
    } on LaplinkException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  Future<void> _delete(String name) async {
    final ok = await confirmAction(context,
        title: 'Delete "$name"?', message: 'It will be moved to the laptop\'s Recycle Bin.', confirmLabel: 'Delete');
    if (!ok) return;
    try {
      await link.request('files.delete', {'path': _join(name), 'confirm': true});
      await _load(_path);
    } on LaplinkException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _path.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _up();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_path.isEmpty ? 'Files' : _path, style: const TextStyle(fontSize: 15)),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => _path.isEmpty ? Navigator.pop(context) : _up(),
          ),
          actions: [IconButton(onPressed: () => _load(_path), icon: const Icon(Icons.refresh))],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center)))
                : _entries.isEmpty
                    ? const Center(child: Text('Empty folder', style: TextStyle(color: AppTheme.secondary)))
                    : ListView.separated(
                        itemCount: _entries.length,
                        separatorBuilder: (_, __) => const Divider(height: 1, color: AppTheme.border),
                        itemBuilder: (context, i) {
                          final e = _entries[i];
                          final name = e['name'] as String;
                          final isDir = e['is_dir'] == true;
                          final atRoots = _path.isEmpty;
                          return ListTile(
                            leading: Icon(isDir ? Icons.folder_rounded : Icons.insert_drive_file_outlined,
                                color: isDir ? AppTheme.primary : AppTheme.secondary),
                            title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: atRoots
                                ? Text(e['writable'] == true ? 'Read / write' : 'Read only',
                                    style: const TextStyle(fontSize: 11))
                                : (isDir ? null : Text(formatBytes((e['size'] as num).toInt()), style: const TextStyle(fontSize: 11))),
                            onTap: isDir ? () => _load(_join(name)) : () => _download(_join(name)),
                            trailing: atRoots
                                ? null
                                : PopupMenuButton<String>(
                                    onSelected: (v) {
                                      if (v == 'download') _download(_join(name));
                                      if (v == 'rename') _rename(name);
                                      if (v == 'delete') _delete(name);
                                    },
                                    itemBuilder: (_) => [
                                      if (!isDir) const PopupMenuItem(value: 'download', child: Text('Download')),
                                      if (_writable) const PopupMenuItem(value: 'rename', child: Text('Rename')),
                                      if (_writable) const PopupMenuItem(value: 'delete', child: Text('Delete')),
                                    ],
                                  ),
                          );
                        },
                      ),
      ),
    );
  }
}
