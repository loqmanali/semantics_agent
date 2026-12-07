// spec: P1.6 fixture screens for the tests: standard widgets, no added semantics.
import 'package:material_ui/material_ui.dart';

class Model extends ChangeNotifier {
  String name = 'Apollo';
  String plan = 'Free';
  bool deleted = false;
  final removed = <String>[];
  final admins = <String>{};
  final alerts = {'Email': false, 'Slack': true};

  void set(void Function() change) {
    change();
    notifyListeners();
  }
}

const plans = ['Free', 'Team', 'Enterprise'];

class FixtureApp extends StatelessWidget {
  const FixtureApp({super.key, required this.model});
  final Model model;

  @override
  Widget build(BuildContext context) =>
      MaterialApp(home: _Screen(model: model));
}

class _Screen extends StatelessWidget {
  const _Screen({required this.model});
  final Model model;

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        bottom: const TabBar(
          tabs: [
            Tab(text: 'General'),
            Tab(text: 'People'),
            Tab(text: 'Alerts'),
          ],
        ),
      ),
      body: ListenableBuilder(
        listenable: model,
        builder: (context, _) => TabBarView(
          children: [_General(model), _People(model), _Alerts(model)],
        ),
      ),
    ),
  );
}

class _General extends StatelessWidget {
  const _General(this.model);
  final Model model;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: TextEditingController(text: model.name),
          decoration: const InputDecoration(labelText: 'Title'),
          onChanged: (v) => model.name = v,
        ),
        const SizedBox(height: 16),
        DropdownMenu<String>(
          label: const Text('Plan'),
          initialSelection: model.plan,
          requestFocusOnTap: false,
          dropdownMenuEntries: [
            for (final p in plans) DropdownMenuEntry(value: p, label: p),
          ],
          onSelected: (v) => model.plan = v ?? model.plan,
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => showDialog<void>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Erase everything?'),
              content: const Text('This cannot be undone.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    model.set(() => model.deleted = true);
                    Navigator.pop(context);
                  },
                  child: const Text('Erase'),
                ),
              ],
            ),
          ),
          child: const Text('Reset'),
        ),
      ],
    ),
  );
}

class _People extends StatelessWidget {
  const _People(this.model);
  final Model model;

  @override
  Widget build(BuildContext context) {
    // A dropped person leaves the list. spec: P17.3
    final people = [
      for (var i = 0; i < 100; i++)
        if (!model.removed.contains('Person $i')) 'Person $i',
    ];
    return ListView.builder(
      itemCount: people.length,
      itemBuilder: (context, i) {
        final who = people[i];
        return ListTile(
          title: Text(who),
          subtitle: Text(model.admins.contains(who) ? 'Lead' : 'Guest'),
          trailing: PopupMenuButton<String>(
            onSelected: (a) => model.set(
              () =>
                  a == 'lead' ? model.admins.add(who) : model.removed.add(who),
            ),
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'lead', child: Text('Make lead')),
              PopupMenuItem(value: 'drop', child: Text('Drop')),
            ],
          ),
        );
      },
    );
  }
}

class _Alerts extends StatelessWidget {
  const _Alerts(this.model);
  final Model model;

  @override
  Widget build(BuildContext context) => ListView(
    children: [
      for (final e in model.alerts.entries) ...[
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 4),
          child: Text(e.key, style: Theme.of(context).textTheme.titleMedium),
        ),
        SwitchListTile(
          title: const Text('Daily summary'),
          value: e.value,
          onChanged: (v) => model.set(() => model.alerts[e.key] = v),
        ),
      ],
    ],
  );
}

/// A spinner that never settles: a transient callback stays pending.
class AnimatedFixture extends StatelessWidget {
  const AnimatedFixture({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: Column(
        children: [
          TextButton(onPressed: () {}, child: Text('Busy')),
          CircularProgressIndicator(),
        ],
      ),
    ),
  );
}

/// spec: P5.1-P5.3 an obscured field, and a segmented control built from
/// tappable `Semantics(button:, selected:)` nodes; 'Plain' sets no selected state.
class SecretFixture extends StatelessWidget {
  const SecretFixture({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: Column(
        children: [
          TextField(
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Secret'),
          ),
          Row(
            children: [
              for (final (i, name) in ['Day', 'Week'].indexed)
                Semantics(
                  button: true,
                  selected: i == 0,
                  child: GestureDetector(
                    onTap: () {},
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(name),
                    ),
                  ),
                ),
              Semantics(
                button: true,
                child: GestureDetector(
                  onTap: () {},
                  child: const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text('Plain'),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
