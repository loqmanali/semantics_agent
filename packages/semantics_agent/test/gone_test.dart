// spec: P17 checking that something is gone: `expectGone` passes when nothing
// on screen matches after every list was scrolled to its ends, and fails when
// something does.
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

void main() {
  for (final platform in [
    TargetPlatform.android,
    TargetPlatform.macOS,
    TargetPlatform.iOS,
  ]) {
    testPlatform = platform;

    // spec: P17.1, P17.3 a removed row, out of view at first, is gone; the
    // steps after the check run; allow is asked as for expect.
    bridgeTest('expectGone passes after a removal in a long list', (t) async {
      final asked = <String>[];
      final (b, m) = await open(
        t,
        allow: (a) {
          asked.add('${a.action}:${a.ref}');
          return true;
        },
      );
      await b.act({
        'steps': [step('People', 'press')],
      });
      expect(await b.query({'text': 'Person 80'}), startsWith('No match'));
      final out = await b.act({
        'steps': [
          step('Person 80', 'press', ['Drop']),
          step('Person 80', 'expectGone'),
          step('Person 81', 'press', ['Make lead']),
        ],
      });
      expect(out['ok'], true, reason: '$out');
      expect(m.removed, ['Person 80']);
      expect(m.admins, {'Person 81'});
      final gone = (out['steps'] as List)[1] as Map;
      expect(gone, {'ref': 'Person 80', 'action': 'expectGone', 'diff': []});
      expect(asked, contains('expectGone:Person 80'));
    });

    // spec: P17.1, P17.3 present on screen: fails, naming it and where.
    bridgeTest('expectGone fails on what is on screen', (t) async {
      final (b, _) = await open(t);
      await b.act({
        'steps': [step('People', 'press')],
      });
      final out = await b.act({
        'steps': [step('Person 1', 'expectGone'), step('Person 2', 'press')],
      });
      expect(out['ok'], false);
      expect((out['error'] as Map)['step'], 0);
      expect(
        message(out),
        '"Person 1" is on screen: People > Show menu (Person 1).',
      );
      expect(out['steps'], isEmpty);
    });

    // spec: P17.3 present in a row not built yet: found by scrolling, fails.
    bridgeTest('expectGone fails on a row it scrolls to', (t) async {
      final (b, _) = await open(t);
      await b.act({
        'steps': [step('People', 'press')],
      });
      final out = await b.act({
        'steps': [step('Person 90', 'expectGone')],
      });
      expect(out['ok'], false);
      expect(message(out), startsWith('"Person 90" is on screen:'));
    });

    // spec: P17.2, P17.3 another tab is not searched: a name there passes.
    bridgeTest('expectGone does not search another tab', (t) async {
      final (b, _) = await open(t);
      final out = await b.act({
        'steps': [step('Person 1', 'expectGone')],
      });
      expect(out['ok'], true, reason: '$out');
    });
  }
}
