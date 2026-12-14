import 'package:flutter/material.dart';

import '../../core/models/entities.dart';
import '../../core/networking/connection_service.dart';
import '../../core/networking/protocol.dart';
import '../../shared/themes/app_theme.dart';
import '../../shared/widgets/common.dart';

class AppsScreen extends StatefulWidget {
  const AppsScreen({super.key});
  @override
  State<AppsScreen> createState() => _AppsScreenState();
}

class _AppsScreenState extends State<AppsScreen> {
  final link = ConnectionService.instance;
  List<AppEntry> _apps = [];
  List<String> _cats = [], _recents = [], _favs = [];
  String _q = '';
  String? _cat;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await link.call('apps', 'list', {
        if (_q.isNotEmpty) 'query': _q,
        if (_cat != null) 'category': _cat,
      });
      if (!mounted) return;
      setState(() {
        _apps = ((r['apps'] as List?) ?? const [])
            .map((e) => AppEntry.fromJson((e as Map).cast<String, dynamic>()))
            .toList();
        _cats = ((r['categories'] as List?) ?? const []).cast<String>();
        _recents = ((r['recents'] as List?) ?? const []).cast<String>();
        _favs = ((r['favorites'] as List?) ?? const []).cast<String>();
        _loading = false;
      });
    } on LaplinkException catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showMsg(context, e.message);
      }
    }
  }

  AppEntry? _byId(String id) => _apps.where((a) => a.id == id).firstOrNull;

  Future<void> _launch(AppEntry a) async {
    if (await run(context, 'apps', 'launch', {
          'id': a.id,
        }, 'Opening ${a.name}') !=
        null)
      _load();
  }

  Widget _tile(AppEntry a) => ListTile(
    dense: true,
    leading: Icon(
      a.kind == 'link' ? Icons.link_rounded : Icons.apps_rounded,
      color: AppTheme.primary,
    ),
    title: Text(a.name),
    subtitle: Text(a.category, style: const TextStyle(fontSize: 11)),
    trailing: IconButton(
      icon: Icon(
        a.favorite ? Icons.star_rounded : Icons.star_border_rounded,
        color: a.favorite ? AppTheme.warning : AppTheme.secondary,
      ),
      onPressed: () async {
        await run(context, 'apps', 'favorite', {
          'id': a.id,
          'value': !a.favorite,
        });
        _load();
      },
    ),
    onTap: () => _launch(a),
  );

  @override
  Widget build(BuildContext context) {
    final favs = _favs.map(_byId).whereType<AppEntry>().toList();
    final recents = _recents.map(_byId).whereType<AppEntry>().take(5).toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Applications'),
        actions: [
          IconButton(
            tooltip: 'Rescan',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () async {
              await run(context, 'apps', 'refresh');
              _load();
            },
          ),
          IconButton(
            tooltip: 'Add shortcut',
            icon: const Icon(Icons.add_rounded),
            onPressed: _addShortcut,
          ),
        ],
      ),
      body: NeedsConnection(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search_rounded),
                  hintText: 'Search applications',
                  isDense: true,
                ),
                onChanged: (v) {
                  _q = v;
                  _load();
                },
              ),
            ),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: const Text('All'),
                      selected: _cat == null,
                      onSelected: (_) {
                        _cat = null;
                        _load();
                      },
                    ),
                  ),
                  for (final c in _cats)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(c),
                        selected: _cat == c,
                        onSelected: (_) {
                          _cat = c;
                          _load();
                        },
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      children: [
                        if (_q.isEmpty && _cat == null && favs.isNotEmpty) ...[
                          const Padding(
                            padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
                            child: SectionLabel('Favourites'),
                          ),
                          for (final a in favs) _tile(a),
                        ],
                        if (_q.isEmpty &&
                            _cat == null &&
                            recents.isNotEmpty) ...[
                          const Padding(
                            padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
                            child: SectionLabel('Recently launched'),
                          ),
                          for (final a in recents) _tile(a),
                        ],
                        const Padding(
                          padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
                          child: SectionLabel('All applications'),
                        ),
                        if (_apps.isEmpty)
                          const Padding(
                            padding: EdgeInsets.all(16),
                            child: Text(
                              'No applications found.',
                              style: TextStyle(color: AppTheme.secondary),
                            ),
                          ),
                        for (final a in _apps) _tile(a),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addShortcut() async {
    final name = TextEditingController(), target = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add shortcut'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: target,
              decoration: const InputDecoration(
                labelText: 'https:// link or full path to .exe',
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'For safety the laptop owner must allow adding shortcuts from a phone (allow_remote_shortcut_creation in config.json). Otherwise add them on the laptop.',
              style: TextStyle(fontSize: 11, color: AppTheme.secondary),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (ok == true && name.text.trim().isNotEmpty && mounted) {
      if (await run(context, 'apps', 'add_shortcut', {
            'name': name.text.trim(),
            'target': target.text.trim(),
            'category': 'Custom',
          }, 'Shortcut added') !=
          null)
        _load();
    }
    name.dispose();
    target.dispose();
  }
}
