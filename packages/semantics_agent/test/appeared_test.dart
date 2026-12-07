// spec: P13.1 act lists the components that appeared during the call.
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:semantics_agent/src/reader.dart';
import 'package:semantics_agent/src/report.dart';

import 'harness.dart';

List<Map<String, Object?>> appearedOf(Map<String, Object?> out) => [
  for (final l in (out['appeared'] as List?) ?? const []) parse('$l'),
];

void main() {
  for (final platform in [
    TargetPlatform.android,
    TargetPlatform.macOS,
    TargetPlatform.iOS,
  ]) {
    testPlatform = platform;

    // spec: P13.1, P13.5
    bridgeTest('appeared: a press that opens a dialog lists it', (t) async {
      final (b, _) = await open(t);
      final out = await b.act({
        'steps': [step('Reset', 'press')],
      });
      expect(out['ok'], true, reason: '$out');
      final dialog = appearedOf(out).where((c) => c['kind'] == 'dialog');
      expect(dialog, hasLength(1), reason: '$out');
      expect(dialog.single['text'], contains('This cannot be undone.'));
      expect(appearedOf(out).map((c) => c['label']), contains('Erase'));
    });

    // spec: P13.1, P13.5
    bridgeTest('appeared: a tab switch lists the tab content', (t) async {
      final (b, _) = await open(t);
      final out = await b.act({
        'steps': [step('People', 'press')],
      });
      expect(out['ok'], true, reason: '$out');
      expect(
        appearedOf(out).map((c) => c['row']),
        contains(startsWith('Person 0')),
        reason: '$out',
      );
    });

    // spec: P13.1, P13.5
    bridgeTest('appeared: absent after a plain setValue', (t) async {
      final (b, _) = await open(t);
      final out = await b.act({
        'steps': [
          step('Title', 'setValue', ['Atlas']),
        ],
      });
      expect(out['ok'], true, reason: '$out');
      expect(out.containsKey('appeared'), false, reason: '$out');
    });

    // spec: P13.1 on failure too: what the failed step opened is listed.
    bridgeTest('appeared: returned when a step fails', (t) async {
      final (b, _) = await open(t);
      final out = await b.act({
        'steps': [step('Reset', 'press'), step('Nothing like this', 'press')],
      });
      expect(out['ok'], false);
      expect(appearedOf(out).map((c) => c['kind']), contains('dialog'));
    });
  }

  // spec: P13.1 the cap, the count of the rest, and an obscured value hidden.
  test('appeared: at most 50, more counts the rest, obscured is hidden', () {
    final now = [
      for (var i = 0; i < 60; i++) Entry(id: i, kind: 'text')..label = 'r$i',
    ];
    final first3 = {for (final e in now.take(3)) identity(e)};
    expect(appeared(first3, now)['more'], 7);
    expect(appeared(first3, now)['appeared'], hasLength(50));
    expect(appeared({for (final e in now) identity(e)}, now), isEmpty);
    // spec: P15.2 the same component under a new id is not new.
    final rebuilt = Entry(id: 1000, kind: 'text')..label = 'r0';
    expect(appeared({identity(now.first)}, [rebuilt]), isEmpty);
    expect(appeared(null, now), isEmpty);

    final secret = Entry(id: 99, kind: 'textField')
      ..label = 'Pin'
      ..value = 'raw-secret';
    secret.state['obscured'] = true;
    final out = appeared(const {}, [secret]);
    expect(
      parse((out['appeared'] as List).single as String)['value'],
      '(hidden, 10 characters)',
    );
    expect('$out', isNot(contains('raw-secret')));
  });
}
