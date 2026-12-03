// spec: B1.2, B1.3, B1.4, B1.5, B1.6, B1.7, B1.8 (standard widgets, no added semantics)
import 'package:material_ui/material_ui.dart' hide Visibility;

import 'settings.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.settings});
  final Settings settings;
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final name = TextEditingController(text: widget.settings.name);
  late final visibility = TextEditingController(
    text: _label(widget.settings.visibility),
  );
  bool _dialogOpen = false;

  static String _label(Visibility v) =>
      v.name[0].toUpperCase() + v.name.substring(1);

  @override
  void initState() {
    super.initState();
    widget.settings.addListener(_sync);
  }

  // The model is the source of truth: keep the fields and the dialog in step with it.
  void _sync() {
    final s = widget.settings;
    if (name.text != s.name) name.text = s.name;
    if (visibility.text != _label(s.visibility)) {
      visibility.text = _label(s.visibility);
    }
    final pending = s.pendingRemoval;
    if (pending != null && !_dialogOpen) {
      _dialogOpen = true;
      showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Remove ${pending.name}?'),
          content: Text('${pending.name} will lose access to this project.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Remove'),
            ),
          ],
        ),
      ).then((ok) {
        _dialogOpen = false;
        s.resolveRemoval(ok == true);
      });
    } else if (pending == null && _dialogOpen) {
      Navigator.of(context).pop(null); // answered elsewhere, not by a button
    }
  }

  @override
  void dispose() {
    widget.settings.removeListener(_sync);
    visibility.dispose();
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Project settings'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'General'),
              Tab(text: 'Members'),
              Tab(text: 'Notifications'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            // Rebuilt from the model each time the tab is entered, so the
            // dropdown's initialSelection is never stale.
            ListenableBuilder(
              listenable: s,
              builder: (context, _) => Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: name,
                      decoration: const InputDecoration(
                        labelText: 'Project name',
                      ),
                      onChanged: s.setName,
                    ),
                    const SizedBox(height: 16),
                    DropdownMenu<Visibility>(
                      label: const Text('Visibility'),
                      controller: visibility,
                      initialSelection: s.visibility,
                      requestFocusOnTap: false,
                      dropdownMenuEntries: [
                        for (final v in Visibility.values)
                          DropdownMenuEntry(
                            value: v,
                            label:
                                v.name[0].toUpperCase() + v.name.substring(1),
                          ),
                      ],
                      onSelected: (v) => v == null ? null : s.setVisibility(v),
                    ),
                  ],
                ),
              ),
            ),
            _Members(s),
            _Notifications(s),
          ],
        ),
        bottomNavigationBar: Padding(
          padding: const EdgeInsets.all(12),
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            heightFactor: 1,
            child: FilledButton(
              onPressed: () {
                s.save();
                ScaffoldMessenger.of(context)
                    .showSnackBar(const SnackBar(content: Text('Saved')));
              },
              child: const Text('Save'),
            ),
          ),
        ),
      ),
    );
  }
}

class _Members extends StatelessWidget {
  const _Members(this.s);
  final Settings s;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: s,
    builder: (context, _) => ListView.builder(
      itemCount: s.members.length,
      itemBuilder: (context, i) {
        final m = s.members[i];
        return ListTile(
          title: Text(m.name),
          subtitle: Text(m.role),
          trailing: PopupMenuButton<String>(
            onSelected: (a) =>
                a == 'role' ? s.toggleAdmin(m) : s.requestRemoval(m),
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'role',
                child: Text(m.admin ? 'Make member' : 'Make admin'),
              ),
              const PopupMenuItem(value: 'remove', child: Text('Remove')),
            ],
          ),
        );
      },
    ),
  );
}

class _Notifications extends StatelessWidget {
  const _Notifications(this.s);
  final Settings s;

  static const _labels = {
    'deploy-failures': 'Deploy failures',
    'weekly-digest': 'Weekly digest',
    'mentions': 'Mentions',
    'new-members': 'New members',
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: s,
    builder: (context, _) => ListView(
      children: [
        for (final (title, map) in [
          ('Email', s.email),
          ('Slack', s.slack),
        ]) ...[
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 4),
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
          for (final e in map.entries)
            SwitchListTile(
              title: Text(_labels[e.key]!),
              value: e.value,
              onChanged: (v) => s.setSwitch(map, e.key, v),
            ),
        ],
      ],
    ),
  );
}
