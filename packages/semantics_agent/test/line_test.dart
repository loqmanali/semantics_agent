// spec: P14.1-P14.4 smaller replies: one line per component, an obscured
// value hidden everywhere, and a short list when a step names nothing.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:semantics_agent/src/reader.dart';
import 'package:semantics_agent/src/report.dart';

import 'harness.dart';

Entry entry(
  int id,
  String kind, {
  String label = '',
  List<String> actions = const [],
}) => Entry(id: id, kind: kind)
  ..label = label
  ..actions = actions;

void main() {
  // spec: P14.1
  test('line: fields in order, app text quoted, usual actions left out', () {
    final full = entry(4, 'textField', label: 'Name', actions: ['setValue'])
      ..view = 2
      ..extra = ['Required', 'Max 20']
      ..value = 'say "hi"\nthen go'
      ..row = ['Left', 'Right']
      ..section = ['Account', 'Profile']
      ..text = ['One', 'Two'];
    full.state
      ..['obscured'] = false
      ..['focused'] = true;
    final l = line(full);
    expect(l, isNot(contains('\n')));
    expect(
      l,
      r'n4 textField "Name" view=2 detail="Required | Max 20" '
      r'value="say \"hi\"\nthen go" row="Left | Right" '
      r'section="Account > Profile" focused=true obscured=false '
      r'text="One | Two" [setValue]',
    );
    expect(parse(l)['value'], 'say "hi"\nthen go'); // reads back exactly

    expect(
      line(entry(1, 'button', label: 'Go', actions: ['press'])),
      'n1 button "Go"',
    );
    expect(
      line(entry(2, 'textField', label: 'Q', actions: ['setValue', 'clear'])),
      'n2 textField "Q"',
    );
    expect(line(entry(3, 'header', label: 'Top')), 'n3 header "Top"');
    final off = entry(5, 'button', label: 'Save')..state['disabled'] = true;
    expect(line(off), 'n5 button "Save" disabled=true []');
    final list = entry(6, 'list', actions: ['scrollUp'])..total = 100;
    list.state['scroll'] = '0/500';
    expect(line(list), 'n6 list scroll=0/500 total=100 [scrollUp]');
    expect(
      line(entry(7, 'slider', label: 'Vol', actions: ['increase', 'decrease'])),
      'n7 slider "Vol" [increase, decrease]',
    );
  });

  // spec: P14.2 a raw obscured value, as a hand-built node can carry, is
  // hidden in snapshot and query, and query does not match on it.
  testWidgets('obscured: hidden in snapshot and query, not searched', (
    t,
  ) async {
    final (b, _) = await open(
      t,
      app: Directionality(
        textDirection: TextDirection.ltr,
        child: Semantics(
          textField: true,
          obscured: true,
          label: 'Pin',
          value: 'raw-secret',
          child: const SizedBox(width: 100, height: 40),
        ),
      ),
    );
    try {
      final snap = await b.snapshot();
      expect(snap, contains('textField "Pin" value=(hidden, 10 characters)'));
      expect(snap, isNot(contains('raw-secret')));
      expect(await b.query({'text': 'raw'}), startsWith('No match'));
      final q = await b.query({'text': 'Pin'});
      expect(rows(q).single['value'], '(hidden, 10 characters)');
      expect(q, isNot(contains('raw-secret')));
    } finally {
      b.stop();
    }
  });

  // spec: P14.4
  test(
    'on screen: those sharing a word first, at most 20, then and N more',
    () {
      final all = [
        for (var i = 0; i < 30; i++) entry(i, 'button', label: 'Item $i'),
        entry(30, 'button', label: 'Save draft'),
        entry(31, 'list'),
        entry(32, 'button')..row = ['Draft copy'],
        entry(33, 'button', label: 'حفظ المسودة'),
      ];
      final names = onScreen('Open the DRAFT', all).split(', ');
      expect(names.take(2), ['Save draft', 'Draft copy']);
      expect(names, hasLength(21));
      expect(names.last, 'and 13 more'); // 33 shown, list left out
      expect(onScreen('المسودة', all).split(', ').first, 'حفظ المسودة');
      expect(onScreen('x', all.take(3).toList()), 'Item 0, Item 1, Item 2');
    },
  );

  // spec: P14.4 through act.
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testPlatform = platform;
    bridgeTest('a step that names nothing lists sharing names first', (
      t,
    ) async {
      final (b, _) = await open(t);
      final out = await b.act({
        'steps': [step('Reset everything', 'press')],
      });
      expect(out['ok'], false);
      expect(
        message(out),
        startsWith(
          'No component "Reset everything" that can press. On screen: Reset, ',
        ),
      );
    });
  }
}
