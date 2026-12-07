// spec: P15.1, P15.2 fixes from the package runs: a query that matches
// nothing says so, and `appeared` does not list again what was on screen when
// the call began, even when Flutter rebuilt it with new refs.
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:semantics_agent/src/bridge.dart';

import 'harness.dart';

String identity(Map<String, Object?> c) =>
    '${c['kind']}|${c['label']}|${c['row']}|${c['section']}';

/// The identities on screen now.
Future<Set<String>> onScreen(SemanticsBridge b) async =>
    rows(await b.snapshot()).map(identity).toSet();

/// The `appeared` lines of [out] that were already on screen ([before]).
List<String> listedAgain(Map<String, Object?> out, Set<String> before) => [
  for (final l in (out['appeared'] as List?) ?? const [])
    if (before.contains(identity(parse('$l')))) '$l',
];

void main() {
  for (final platform in [
    TargetPlatform.android,
    TargetPlatform.macOS,
    TargetPlatform.iOS,
  ]) {
    testPlatform = platform;

    // spec: P15.1
    bridgeTest('query: no match says so, and what is searched', (t) async {
      final (b, _) = await open(t);
      final q = await b.query({'text': 'Person 0'});
      expect(q, startsWith('No match among what is built on the screen now.'));
      expect(q, contains('act and expect find them by scrolling'));
    });

    // spec: P15.2 a menu item pressed: the list rebuilt, nothing listed again.
    bridgeTest('appeared: closing a menu lists nothing from before', (t) async {
      final (b, m) = await open(t);
      await b.act({
        'steps': [step('People', 'press')],
      });
      final before = await onScreen(b);
      final out = await b.act({
        'steps': [
          step('Person 1', 'press', ['Make lead']),
        ],
      });
      expect(out['ok'], true, reason: '$out');
      expect(m.admins, {'Person 1'});
      expect(listedAgain(out, before), isEmpty, reason: '$out');
    });

    // spec: P15.2 a dialog confirmed: the page below is not listed again.
    bridgeTest('appeared: confirming a dialog lists nothing from before', (
      t,
    ) async {
      final (b, m) = await open(t);
      final before = await onScreen(b);
      final out = await b.act({
        'steps': [
          step('Reset', 'press'),
          step('dialog', 'press', ['Erase']),
        ],
      });
      expect(out['ok'], true, reason: '$out');
      expect(m.deleted, true);
      expect(listedAgain(out, before), isEmpty, reason: '$out');
    });

    // spec: P15.2 a step that names nothing scrolls the list to its end and
    // back to look: the rows it rebuilt on the way back are not new.
    bridgeTest('appeared: a search that scrolls and comes back lists nothing '
        'from before', (t) async {
      final (b, _) = await open(t);
      await b.act({
        'steps': [step('People', 'press')],
      });
      final before = await onScreen(b);
      final out = await b.act({
        'steps': [step('Nobody here', 'press')],
      });
      expect(out['ok'], false);
      expect(listedAgain(out, before), isEmpty, reason: '$out');
    });

    // spec: P15.3 a press whose menu item is not there closes the menu it
    // opened, so the page is back and the next act finds a row.
    bridgeTest('a wrong menu item closes the menu it opened', (t) async {
      final (b, m) = await open(t);
      await b.act({
        'steps': [step('People', 'press')],
      });
      final out = await b.act({
        'steps': [
          step('Person 1', 'press', ['Nope']),
        ],
      });
      expect(out['ok'], false);
      expect(message(out), startsWith('Nothing to press labelled "Nope".'));
      expect(message(out), isNot(contains('still open')));
      final after = rows(await b.snapshot());
      expect(after.where((c) => c['kind'] == 'menu'), isEmpty);
      expect(after.map((c) => c['row']), contains('Person 1 | Guest'));
      final next = await b.act({
        'steps': [
          step('Person 2', 'press', ['Make lead']),
        ],
      });
      expect(next['ok'], true, reason: '$next');
      expect(m.admins, {'Person 2'});
    });

    // spec: P15.3 a select whose option is not there is closed again.
    bridgeTest('a wrong option closes the select it opened', (t) async {
      final (b, m) = await open(t);
      final out = await b.act({
        'steps': [
          step('Plan', 'setValue', ['Nope']),
        ],
      });
      expect(out['ok'], false);
      final after = rows(await b.snapshot());
      expect(after.firstWhere((c) => c['label'] == 'Plan')['open'], false);
      expect(after.map((c) => c['label']), isNot(contains('Team')));
      expect(m.plan, 'Free');
    });

    // spec: P15.3 a menu the agent opened on purpose stays open, also when a
    // later step names a wrong item in it.
    bridgeTest('a menu opened on purpose stays open', (t) async {
      final (b, _) = await open(t);
      await b.act({
        'steps': [step('People', 'press'), step('Person 1', 'press')],
      });
      final out = await b.act({
        'steps': [
          step('menu', 'press', ['Nope']),
        ],
      });
      expect(out['ok'], false);
      final after = rows(await b.snapshot());
      expect(after.map((c) => c['kind']), contains('menu'));
    });

    // spec: P15.2 away and back in one call: the first tab is not new.
    bridgeTest('appeared: a tab and back lists nothing new', (t) async {
      final (b, _) = await open(t);
      final before = await onScreen(b);
      final out = await b.act({
        'steps': [step('People', 'press'), step('General', 'press')],
      });
      expect(out['ok'], true, reason: '$out');
      expect(listedAgain(out, before), isEmpty, reason: '$out');
    });
  }
}
