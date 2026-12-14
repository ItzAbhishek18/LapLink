import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/models/entities.dart';
import '../../core/networking/connection_service.dart';
import '../../core/networking/protocol.dart';
import '../../core/services/transfer_service.dart';
import '../../core/utils/format.dart';
import '../../shared/themes/app_theme.dart';
import '../../shared/widgets/common.dart';

class FilesScreen extends StatefulWidget {
  const FilesScreen({super.key});
  @override
  State<FilesScreen> createState() => _FilesScreenState();
}

class _FilesScreenState extends State<FilesScreen> {
  final link = ConnectionService.instance;
  final ts = TransferService.instance;
  String _path = '';
  List<FileEntry> _entries = [];
  List<SearchHit>? _hits;
  bool _writable = false, _loading = true, _truncated = false;
  String _filter = '', _err = '';

  @override
  void initState() {
    super.initState();
    _go('');
  }

  Future<void> _go(String path) async {
    setState(() {
      _loading = true;
      _err = '';
      _hits = null;
      _filter = '';
    });
    try {
      final r = await link.call('files', 'list', {'path': path});
      if (!mounted) return;
      setState(() {
        _path = (r['path'] ?? '') as String;
        _writable = r['writable'] == true;
        _entries = ((r['entries'] as List?) ?? const [])
            .map((e) => FileEntry.fromJson((e as Map).cast<String, dynamic>()))
            .toList();
        _loading = false;
      });
    } on LaplinkException catch (e) {
      if (mounted)
        setState(() {
          _loading = false;
          _err = e.message;
        });
    }
  }

  String _join(String name) => _path.isEmpty ? name : '$_path/$name';
  String get _parent =>
      _path.contains('/') ? _path.substring(0, _path.lastIndexOf('/')) : '';

  Future<void> _search(String q) async {
    if (q.trim().isEmpty || _path.isEmpty) return;
    setState(() => _loading = true);
    try {
      final r = await link.call('files', 'search', {
        'path': _path,
        'query': q.trim(),
      });
      if (!mounted) return;
      setState(() {
        _hits = ((r['results'] as List?) ?? const [])
            .map((e) => SearchHit.fromJson((e as Map).cast<String, dynamic>()))
            .toList();
        _truncated = r['truncated'] == true;
        _loading = false;
      });
    } on LaplinkException catch (e) {
      if (mounted)
        setState(() {
          _loading = false;
          _err = e.message;
        });
    }
  }

  Future<void> _details(String vpath, String name, bool isDir) async {
    Map<String, dynamic>? st;
    try {
      st = await link.call('files', 'stat', {'path': vpath});
    } on LaplinkException catch (e) {
      if (mounted) showMsg(context, e.message);
      return;
    }
    if (!mounted) return;
    final writable = st['writable'] == true;
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              KV('Location', vpath),
              KV(
                'Type',
                isDir
                    ? 'Folder'
                    : ((st!['ext'] as String).isEmpty
                          ? 'File'
                          : '.${st['ext']} file'),
              ),
              if (!isDir) KV('Size', formatBytes((st!['size'] as num))),
              KV(
                'Modified',
                DateTime.fromMillisecondsSinceEpoch(
                  ((st!['modified'] as num) * 1000).round(),
                ).toString().substring(0, 16),
              ),
              KV('Access', writable ? 'Read & write' : 'Read-only'),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  if (isDir)
                    FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _go(vpath);
                      },
                      icon: const Icon(Icons.folder_open_rounded),
                      label: const Text('Open'),
                    ),
                  if (!isDir)
                    FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _download(vpath, name);
                      },
                      icon: const Icon(Icons.download_rounded),
                      label: const Text('Download'),
                    ),
                  if (writable)
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _rename(vpath, name);
                      },
                      icon: const Icon(Icons.edit_rounded),
                      label: const Text('Rename'),
                    ),
                  if (writable)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.danger,
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _delete(vpath, name);
                      },
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: const Text('Delete'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _download(String vpath, String name) async {
    final p = link.profile;
    if (p == null) return;
    await ts.download(p, vpath, name);
    if (mounted) {
      showMsg(context, 'Downloading $name');
      _transfers();
    }
  }

  Future<String?> _ask(String title, String initial) async {
    final c = TextEditingController(text: initial);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    c.dispose();
    return (v == null || v.isEmpty) ? null : v;
  }

  Future<void> _rename(String vpath, String name) async {
    final n = await _ask('Rename', name);
    if (n == null || n == name || !mounted) return;
    if (await run(context, 'files', 'rename', {
          'path': vpath,
          'new_name': n,
        }, 'Renamed') !=
        null)
      _go(_path);
  }

  Future<void> _delete(String vpath, String name) async {
    if (!await confirmAction(
      context,
      title: 'Delete "$name"?',
      message: 'It is moved to the laptop\'s Recycle Bin.',
      confirmLabel: 'Delete',
    ))
      return;
    if (mounted &&
        await run(context, 'files', 'delete', {
              'path': vpath,
              'confirm': true,
            }, 'Moved to Recycle Bin') !=
            null)
      _go(_path);
  }

  Future<void> _mkdir() async {
    final n = await _ask('New folder', '');
    if (n == null || !mounted) return;
    if (await run(context, 'files', 'mkdir', {
          'path': _join(n),
        }, 'Folder created') !=
        null)
      _go(_path);
  }

  Future<void> _upload() async {
    final r = await FilePicker.platform.pickFiles();
    final path = r?.files.single.path;
    final p = link.profile;
    if (path == null || p == null) return;
    final file = File(path);
    final dest = _join(file.uri.pathSegments.last);
    await ts.upload(p, dest, file);
    if (mounted) {
      showMsg(context, 'Uploading ${file.uri.pathSegments.last}');
      _transfers();
    }
  }

  void _transfers() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => ListenableBuilder(
      listenable: ts,
      builder: (c, _) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Transfers',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              if (ts.transfers.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                    'No transfers yet.',
                    style: TextStyle(color: AppTheme.secondary),
                  ),
                ),
              for (final t in ts.transfers.take(8))
                ListenableBuilder(
                  listenable: t,
                  builder: (c, _) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      t.upload ? Icons.upload_rounded : Icons.download_rounded,
                      color: AppTheme.primary,
                    ),
                    title: Text(
                      t.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: t.status == TransferStatus.running
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 4),
                              LinearProgressIndicator(value: t.fraction),
                              const SizedBox(height: 2),
                              Text(
                                '${formatBytes(t.done)}${t.total != null ? ' / ${formatBytes(t.total!)}' : ''}',
                                style: const TextStyle(fontSize: 11),
                              ),
                            ],
                          )
                        : Text(
                            switch (t.status) {
                              TransferStatus.done =>
                                t.upload
                                    ? 'Sent to the laptop'
                                    : 'Saved in LAPLINK folder of this app',
                              TransferStatus.cancelled => 'Cancelled',
                              _ => 'Failed: ${t.error}',
                            },
                            style: TextStyle(
                              fontSize: 11,
                              color: t.status == TransferStatus.failed
                                  ? AppTheme.danger
                                  : AppTheme.secondary,
                            ),
                          ),
                    trailing: t.status == TransferStatus.running
                        ? IconButton(
                            tooltip: 'Cancel',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: t.cancel,
                          )
                        : null,
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final shown = _entries
        .where(
          (e) =>
              _filter.isEmpty ||
              e.name.toLowerCase().contains(_filter.toLowerCase()),
        )
        .toList();
    return PopScope(
      canPop: _path.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _go(_parent);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _path.isEmpty ? 'Files' : _path,
            style: const TextStyle(fontSize: 15),
          ),
          leading: _path.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.arrow_upward_rounded),
                  onPressed: () => _go(_parent),
                ),
          actions: [
            ListenableBuilder(
              listenable: ts,
              builder: (_, __) {
                final n = ts.transfers
                    .where((t) => t.status == TransferStatus.running)
                    .length;
                return IconButton(
                  tooltip: 'Transfers',
                  onPressed: _transfers,
                  icon: Badge(
                    isLabelVisible: n > 0,
                    label: Text('$n'),
                    child: const Icon(Icons.swap_vert_rounded),
                  ),
                );
              },
            ),
            if (_writable)
              IconButton(
                tooltip: 'New folder',
                icon: const Icon(Icons.create_new_folder_outlined),
                onPressed: _mkdir,
              ),
            if (_writable)
              IconButton(
                tooltip: 'Upload',
                icon: const Icon(Icons.upload_file_rounded),
                onPressed: _upload,
              ),
          ],
        ),
        body: NeedsConnection(
          child: Column(
            children: [
              if (_path.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: TextField(
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search_rounded),
                      hintText: 'Filter here, or press search to look inside subfolders',
                      isDense: true,
                      suffixIcon: _hits != null
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () => setState(() {
                                _hits = null;
                                _filter = '';
                              }),
                            )
                          : null,
                    ),
                    textInputAction: TextInputAction.search,
                    onChanged: (v) => setState(() => _filter = v),
                    onSubmitted: _search,
                  ),
                ),
              if (_loading) const LinearProgressIndicator(minHeight: 2),
              if (_err.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _err,
                    style: const TextStyle(color: AppTheme.danger),
                  ),
                ),
              Expanded(
                child: _hits != null
                    ? ListView(
                        children: [
                          if (_hits!.isEmpty)
                            const Padding(
                              padding: EdgeInsets.all(16),
                              child: Text(
                                'No matches.',
                                style: TextStyle(color: AppTheme.secondary),
                              ),
                            ),
                          for (final h in _hits!)
                            ListTile(
                              dense: true,
                              leading: Icon(
                                h.isDir
                                    ? Icons.folder_rounded
                                    : Icons.insert_drive_file_outlined,
                                color: h.isDir
                                    ? AppTheme.warning
                                    : AppTheme.secondary,
                              ),
                              title: Text(h.name),
                              subtitle: Text(
                                h.path,
                                style: const TextStyle(fontSize: 11),
                              ),
                              onTap: () => _details(h.path, h.name, h.isDir),
                            ),
                          if (_truncated)
                            const Padding(
                              padding: EdgeInsets.all(12),
                              child: Text(
                                'Showing the first results only. Narrow the search.',
                                style: TextStyle(
                                  color: AppTheme.secondary,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                        ],
                      )
                    : RefreshIndicator(
                        onRefresh: () => _go(_path),
                        child: ListView(
                          children: [
                            if (!_loading && shown.isEmpty && _err.isEmpty)
                              const Padding(
                                padding: EdgeInsets.all(24),
                                child: Center(
                                  child: Text(
                                    'This folder is empty.',
                                    style: TextStyle(color: AppTheme.secondary),
                                  ),
                                ),
                              ),
                            for (final e in shown)
                              ListTile(
                                dense: true,
                                leading: Icon(
                                  e.isDir
                                      ? Icons.folder_rounded
                                      : Icons.insert_drive_file_outlined,
                                  color: e.isDir
                                      ? AppTheme.warning
                                      : AppTheme.secondary,
                                ),
                                title: Text(
                                  e.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(
                                  e.isDir
                                      ? (_path.isEmpty
                                            ? (e.writable
                                                  ? 'Read & write'
                                                  : 'Read-only')
                                            : 'Folder')
                                      : '${formatBytes(e.size)}${e.ext.isEmpty ? '' : ' · .${e.ext}'}',
                                  style: const TextStyle(fontSize: 11),
                                ),
                                trailing: _path.isEmpty
                                    ? null
                                    : IconButton(
                                        icon: const Icon(
                                          Icons.more_vert_rounded,
                                          size: 20,
                                        ),
                                        onPressed: () => _details(
                                          _join(e.name),
                                          e.name,
                                          e.isDir,
                                        ),
                                      ),
                                onTap: () => e.isDir
                                    ? _go(_join(e.name))
                                    : _details(_join(e.name), e.name, false),
                              ),
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
