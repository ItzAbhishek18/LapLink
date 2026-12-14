import 'package:flutter/material.dart';

import '../../core/models/entities.dart';
import '../../core/networking/connection_service.dart';
import '../../core/networking/protocol.dart';
import '../../shared/themes/app_theme.dart';
import '../../shared/widgets/common.dart';

class AutomationScreen extends StatefulWidget {
  const AutomationScreen({super.key});
  @override
  State<AutomationScreen> createState() => _AutomationScreenState();
}

class _AutomationScreenState extends State<AutomationScreen> {
  final link = ConnectionService.instance;
  List<AutoProfile> _profiles = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await link.call('automation', 'list');
      if (mounted)
        setState(() {
          _profiles = ((r['profiles'] as List?) ?? const [])
              .map(
                (e) => AutoProfile.fromJson((e as Map).cast<String, dynamic>()),
              )
              .toList();
          _loading = false;
        });
    } on LaplinkException catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showMsg(context, e.message);
      }
    }
  }

  Future<void> _run(AutoProfile p) async {
    final r = await run(context, 'automation', 'run', {'id': p.id});
    if (r == null || !mounted) return;
    final results = ((r['results'] as List?) ?? const []).cast<Map>();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${p.name}: ${r['completed']}/${r['total']} steps'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final s in results)
              Row(
                children: [
                  Icon(
                    s['ok'] == true
                        ? Icons.check_circle_rounded
                        : Icons.error_rounded,
                    size: 18,
                    color: s['ok'] == true ? AppTheme.success : AppTheme.danger,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${s['action']}${s['ok'] == true ? '' : '  (${s['error']})'}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _edit([AutoProfile? p]) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => _EditProfile(profile: p)),
    );
    if (saved == true) _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Automation')),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => _edit(),
      icon: const Icon(Icons.add_rounded),
      label: const Text('New mode'),
    ),
    body: NeedsConnection(
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 90),
              children: [
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text(
                    'A mode is a list of steps run in order: launch apps, press keys, control media, lock. Only these approved actions are available; nothing can run arbitrary commands.',
                    style: TextStyle(color: AppTheme.secondary, fontSize: 12),
                  ),
                ),
                if (_profiles.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(
                      child: Text(
                        'No modes yet. Try "Study mode" or "Work mode".',
                        style: TextStyle(color: AppTheme.secondary),
                      ),
                    ),
                  ),
                for (final p in _profiles)
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.bolt_rounded,
                              color: AppTheme.primary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                p.name,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Edit',
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => _edit(p),
                            ),
                            IconButton(
                              tooltip: 'Delete',
                              icon: const Icon(Icons.delete_outline_rounded),
                              onPressed: () async {
                                if (await confirmAction(
                                      context,
                                      title: 'Delete "${p.name}"?',
                                      message: 'This mode is removed from the laptop.',
                                      confirmLabel: 'Delete',
                                    ) &&
                                    mounted) {
                                  await run(context, 'automation', 'delete', {
                                    'id': p.id,
                                  });
                                  _load();
                                }
                              },
                            ),
                          ],
                        ),
                        for (final s in p.steps)
                          Padding(
                            padding: const EdgeInsets.only(left: 34, top: 2),
                            child: Text(
                              '• ${s.label}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.secondary,
                              ),
                            ),
                          ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () => _run(p),
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: const Text('Run'),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    ),
  );
}

class _EditProfile extends StatefulWidget {
  final AutoProfile? profile;
  const _EditProfile({this.profile});
  @override
  State<_EditProfile> createState() => _EditProfileState();
}

class _EditProfileState extends State<_EditProfile> {
  late final TextEditingController _name = TextEditingController(
    text: widget.profile?.name ?? '',
  );
  late final List<AutoStep> _steps = [...?widget.profile?.steps];

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final kind = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final e in const {
              'app': 'Launch an application',
              'play': 'Play / pause',
              'mute': 'Mute / unmute',
              'volup': 'Volume up',
              'voldown': 'Volume down',
              'key': 'Press keys / shortcut',
              'lock': 'Lock laptop',
              'wait': 'Wait',
            }.entries)
              ListTile(
                title: Text(e.value),
                onTap: () => Navigator.pop(ctx, e.key),
              ),
          ],
        ),
      ),
    );
    if (kind == null || !mounted) return;
    AutoStep? s;
    switch (kind) {
      case 'app':
        final r = await run(context, 'apps', 'list');
        if (r == null || !mounted) return;
        final apps = ((r['apps'] as List?) ?? const [])
            .map((e) => AppEntry.fromJson((e as Map).cast<String, dynamic>()))
            .toList();
        final a = await showDialog<AppEntry>(
          context: context,
          builder: (ctx) => SimpleDialog(
            title: const Text('Choose application'),
            children: [
              SizedBox(
                height: 360,
                width: 300,
                child: ListView(
                  children: [
                    for (final x in apps)
                      ListTile(
                        dense: true,
                        title: Text(x.name),
                        onTap: () => Navigator.pop(ctx, x),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
        if (a != null)
          s = AutoStep('apps', 'launch', {'id': a.id, 'name': a.name});
      case 'play':
        s = const AutoStep('media', 'play_pause');
      case 'mute':
        s = const AutoStep('media', 'mute');
      case 'volup':
        s = const AutoStep('media', 'volume_up', {'steps': 3});
      case 'voldown':
        s = const AutoStep('media', 'volume_down', {'steps': 3});
      case 'lock':
        s = const AutoStep('power', 'lock');
      case 'wait':
        final secs = await _number('Wait how many seconds? (1-10)', '2');
        if (secs != null)
          s = AutoStep('automation', 'wait', {
            'ms': (secs.clamp(1, 10) * 1000).round(),
          });
      case 'key':
        s = await _keyStep();
    }
    if (s != null && mounted) setState(() => _steps.add(s!));
  }

  Future<double?> _number(String title, String initial) async {
    final c = TextEditingController(text: initial);
    final v = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, keyboardType: TextInputType.number),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, double.tryParse(c.text)),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    c.dispose();
    return v;
  }

  Future<AutoStep?> _keyStep() async {
    final key = TextEditingController();
    final mods = <String>{};
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Press keys'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: key,
                decoration: const InputDecoration(
                  labelText:
                      'Key (a-z, 0-9, f1-f12, enter, tab, escape, win …)',
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: [
                  for (final m in const ['ctrl', 'alt', 'shift', 'win'])
                    FilterChip(
                      label: Text(m),
                      selected: mods.contains(m),
                      onSelected: (v) =>
                          set(() => v ? mods.add(m) : mods.remove(m)),
                    ),
                ],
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
      ),
    );
    final k = key.text.trim().toLowerCase();
    key.dispose();
    return ok == true && k.isNotEmpty
        ? AutoStep('keyboard', 'press', {
            'key': k,
            if (mods.isNotEmpty) 'modifiers': mods.toList(),
          })
        : null;
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty || _steps.isEmpty)
      return showMsg(context, 'Give the mode a name and at least one step.');
    final r = await run(context, 'automation', 'save', {
      if (widget.profile != null) 'id': widget.profile!.id,
      'name': _name.text.trim(),
      'steps': _steps.map((s) => s.toJson()).toList(),
    });
    if (r != null && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.profile == null ? 'New mode' : 'Edit mode'),
      actions: [TextButton(onPressed: _save, child: const Text('Save'))],
    ),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          controller: _name,
          decoration: const InputDecoration(
            labelText: 'Name (e.g. Study mode)',
          ),
          maxLength: 40,
        ),
        Wrap(
          spacing: 6,
          children: [
            for (final t in const ['Gaming mode', 'Study mode', 'Work mode'])
              ActionChip(
                label: Text(t),
                onPressed: () => setState(() => _name.text = t),
              ),
          ],
        ),
        const SectionLabel('Steps (run in order)'),
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          onReorder: (a, b) => setState(() {
            if (b > a) b--;
            _steps.insert(b, _steps.removeAt(a));
          }),
          children: [
            for (var i = 0; i < _steps.length; i++)
              ListTile(
                key: ValueKey('$i-${_steps[i].label}'),
                dense: true,
                leading: CircleAvatar(
                  radius: 12,
                  child: Text('${i + 1}', style: const TextStyle(fontSize: 11)),
                ),
                title: Text(_steps[i].label),
                trailing: IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => setState(() => _steps.removeAt(i)),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _steps.length >= 20 ? null : _add,
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add step'),
        ),
      ],
    ),
  );
}
