// spec: B3.3 (registry: snapshot shape, invoke, allow, source tag, cancel, confirm)
import 'package:bench_app/bridge/registry.dart';
import 'package:bench_app/check.dart';
import 'package:bench_app/settings.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> step(String ref, String action, [List<Object?>? args]) => {
  'ref': ref,
  'action': action,
  'args': ?args,
};

final taskSteps = [
  step('Project name', 'setValue', ['Atlas']),
  step('Visibility', 'setValue', ['Internal']),
  step('Priya Shah', 'press', ['Make admin']),
  step('Tom Becker', 'press', ['Remove']),
  step('dialog', 'press', ['Remove']),
  step('Notifications > Email > Deploy failures', 'setChecked', [true]),
  step('Notifications > Email > Weekly digest', 'setChecked', [false]),
  step('Save', 'press'),
];

void main() {
  test('snapshot shape', () {
    final snap = Bridge(Settings()).snapshot();
    final name = snap.first;
    expect(name, {
      'ref': 'c1',
      'kind': 'input',
      'label': 'Project name',
      'section': 'General',
      'value': 'Apollo',
      'actions': ['setValue', 'clear'],
    });
    final select = snap[1];
    expect((select['items'] as List).length, 3); // options while closed
    expect(
      snap
          .where(
            (c) => c['kind'] == 'switch' && c['label'] == 'Deploy failures',
          )
          .map((c) => c['section']),
      ['Notifications > Email', 'Notifications > Slack'],
    );
    expect(snap.last['more'], 19); // 24 menus, 5 listed
  });

  test('invoke: the whole task in one act passes the check', () async {
    final s = Settings();
    final out = await Bridge(s, allow: (_) => true).act({'steps': taskSteps});
    expect(out['ok'], true, reason: '$out');
    expect(checkSaves(s.saves), isEmpty);
  });

  test('duplicate label without a section is ambiguous', () async {
    final out = await Bridge(Settings()).act({
      'steps': [
        step('Deploy failures', 'setChecked', [true]),
      ],
    });
    expect(out['ok'], false);
    expect(((out['error'] as Map)['message'] as String), contains('ambiguous'));
  });

  test('allow refusal stops the step and later ones', () async {
    final s = Settings();
    final seen = <String>[];
    final b = Bridge(
      s,
      allow: (a) {
        seen.add('${a.action}:${a.ref}');
        return a.action != 'setChecked';
      },
    );
    final out = await b.act({
      'steps': [
        step('Project name', 'setValue', ['Atlas']),
        step('Notifications > Email > Mentions', 'setChecked', [false]),
        step('Project name', 'setValue', ['Never']),
      ],
    });
    expect(out['ok'], false);
    expect(s.name, 'Atlas');
    expect(s.email['mentions'], true);
    expect(seen, ['setValue:c1', 'setChecked:c5']);
  });

  test('changes carry the agent source; user changes do not', () async {
    final s = Settings();
    final sources = <String>[];
    s.guard = (key, value, d) => sources.add('$key:${d.source.name}');
    await Bridge(s, allow: (_) => true).act({
      'steps': [
        step('Project name', 'setValue', ['Atlas']),
      ],
    });
    s.setVisibility(Visibility.public);
    expect(sources, ['name:agent', 'visibility:user']);
  });

  test('the app can cancel an agent change', () async {
    final s = Settings();
    s.guard = (key, value, d) {
      if (d.source == ChangeSource.agent && key == 'name') d.cancel();
    };
    final out = await Bridge(s, allow: (_) => true).act({
      'steps': [
        step('Project name', 'setValue', ['Atlas']),
      ],
    });
    expect(out['ok'], false);
    expect(s.name, 'Apollo');
  });

  test(
    'confirm: removal needs allow, and allow sees the confirm text',
    () async {
      final s = Settings();
      final steps = [
        step('Tom Becker', 'press', ['Remove']),
        step('dialog', 'press', ['Remove']),
      ];
      final none = await Bridge(s).act({'steps': steps});
      expect(
        ((none['error'] as Map)['message'] as String),
        startsWith('Needs a person'),
      );
      expect(s.members.length, 24);

      final asked = <AgentAction>[];
      final yes =
          await Bridge(
            s,
            allow: (a) {
              asked.add(a);
              return true;
            },
          ).act({
            'steps': [
              step('dialog', 'press', ['Remove']),
            ],
          });
      expect(yes['ok'], true, reason: '$yes');
      expect(s.members.length, 23);
      expect(asked.single.confirm, 'Remove Tom Becker from the project');

      final no = await Bridge(
        Settings(),
        allow: (a) => a.confirm == null,
      ).act({'steps': steps});
      expect(((no['error'] as Map)['message'] as String), contains('said no'));
    },
  );
}
