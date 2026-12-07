// spec: P16 close guesses find their component: an item named by part of its
// words, a path whose sections are named by their words, and failure
// messages that say what to do next.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:semantics_agent/src/reader.dart';
import 'package:semantics_agent/src/report.dart';

import 'harness.dart';

/// A row with a menu whose items overlap in words.
class _Menu extends StatelessWidget {
  const _Menu(this.picked);
  final List<String> picked;

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: ListTile(
        title: const Text('Row one'),
        trailing: PopupMenuButton<String>(
          onSelected: picked.add,
          itemBuilder: (context) => const [
            PopupMenuItem(value: 'Remove', child: Text('Remove')),
            PopupMenuItem(value: 'Remove admin', child: Text('Remove admin')),
            PopupMenuItem(value: 'Make admin', child: Text('Make admin')),
          ],
        ),
      ),
    ),
  );
}

void main() {
  for (final platform in [
    TargetPlatform.android,
    TargetPlatform.macOS,
    TargetPlatform.iOS,
  ]) {
    testPlatform = platform;

    // spec: P16.1 one item holds every word: it is pressed, and changed
    // gives its label.
    bridgeTest('an item named by part of its words is pressed', (t) async {
      final (b, m) = await open(t);
      await b.act({
        'steps': [step('People', 'press')],
      });
      final out = await b.act({
        'steps': [
          step('Person 1', 'press', ['LEAD']),
        ],
      });
      expect(out['ok'], true, reason: '$out');
      expect(
        (out['steps'] as List).single,
        containsPair('changed', 'Make lead'),
      );
      expect(m.admins, {'Person 1'});
    });

    // spec: P16.1, P16.4 an exact label wins over one that holds the words;
    // two that hold them is a failure that lists them, and nothing is pressed.
    bridgeTest('an exact item wins; two containing items fail', (t) async {
      final picked = <String>[];
      final (b, _) = await open(t, app: _Menu(picked));
      final exact = await b.act({
        'steps': [
          step('Row one', 'press', ['Remove']),
        ],
      });
      expect(exact['ok'], true, reason: '$exact');
      expect(picked, ['Remove']);
      final two = await b.act({
        'steps': [
          step('Row one', 'press', ['admin']),
        ],
      });
      expect(two['ok'], false);
      expect(message(two), contains('"admin" is ambiguous'));
      expect(message(two), contains('Remove admin'));
      expect(message(two), contains('Make admin'));
      expect(picked, ['Remove']); // nothing more was pressed
    });

    // spec: P16.2 the sections named by their words, in any order.
    bridgeTest('a path names its sections by their words', (t) async {
      final (b, m) = await open(t);
      await b.act({
        'steps': [step('Alerts', 'press')],
      });
      final out = await b.act({
        'steps': [
          step('Email alerts > Daily summary', 'setChecked', [true]),
        ],
      });
      expect(out['ok'], true, reason: '$out');
      expect(m.alerts, {'Email': true, 'Slack': true});
      final both = await b.act({
        'steps': [
          step('Alerts > Daily summary', 'setChecked', [false]),
        ],
      });
      expect(both['ok'], false);
      expect(message(both), contains('ambiguous'));
    });

    // spec: P16.4 no fuzzy match for a component named by its label alone.
    bridgeTest('a label alone is never matched by part of it', (t) async {
      final (b, m) = await open(t);
      await b.act({
        'steps': [step('Alerts', 'press')],
      });
      final out = await b.act({
        'steps': [
          step('Email > Daily', 'setChecked', [true]),
        ],
      });
      expect(out['ok'], false);
      expect(message(out), startsWith('No component'));
      expect(m.alerts, {'Email': false, 'Slack': true});
    });

    // spec: P16.3 a name not found after every list was scrolled through.
    bridgeTest('a name not found after scrolling says so', (t) async {
      final (b, _) = await open(t);
      await b.act({
        'steps': [step('People', 'press')],
      });
      final out = await b.act({
        'steps': [
          step('Nobody at all', 'expect', ['Guest']),
        ],
      });
      expect(out['ok'], false);
      expect(
        message(out),
        endsWith(
          'Every list on screen was scrolled to its ends: it is not on this screen.',
        ),
      );
    });

    // spec: P16.3 the message says the menu or list it opened was closed.
    bridgeTest('a wrong item says what it closed', (t) async {
      final (b, _) = await open(t);
      final list = await b.act({
        'steps': [
          step('Plan', 'setValue', ['Nope']),
        ],
      });
      expect(message(list), endsWith('The list was closed.'));
      await b.act({
        'steps': [step('People', 'press')],
      });
      final menu = await b.act({
        'steps': [
          step('Person 1', 'press', ['Nope']),
        ],
      });
      expect(message(menu), endsWith('The menu was closed.'));
    });
  }

  // spec: P16.3 a generic label shows its row text.
  test('on screen: a label with row text shows the row', () {
    final row = Entry(id: 1, kind: 'button')
      ..label = 'Show menu'
      ..row = ['Ada Okafor', 'admin'];
    final plain = Entry(id: 2, kind: 'button')..label = 'Save';
    expect(onScreen('x', [row, plain]), 'Show menu (Ada Okafor), Save');
  });
}
