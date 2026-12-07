// spec: P1.3 (snapshot, query, act), P1.4 (allow), P1.6 (fixture screens, stall, scan)
import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart' show StringCodec;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:semantics_agent/src/bridge.dart';

import 'fixtures.dart';
import 'harness.dart';

void main() {
  for (final platform in [
    TargetPlatform.android,
    TargetPlatform.macOS,
    TargetPlatform.iOS,
  ]) {
    testPlatform = platform;
    bridgeTest('text field: snapshot shows it, setValue changes the model', (
      t,
    ) async {
      final (b, m) = await open(t);
      final field = rows(await b.snapshot())
          .firstWhere((c) => c['label'] == 'Title');
      expect(field['kind'], 'textField');
      expect(field['value'], 'Apollo');
      final out = await b.act({
        'steps': [
          step('Title', 'setValue', ['Atlas']),
          step('Title', 'expect', ['Atlas']),
        ],
      });
      expect(out['ok'], true, reason: '$out');
      expect(m.name, 'Atlas');
      // spec: P14.3 a successful act has no values; its steps say what moved.
      expect(out.containsKey('values'), false);
      expect((out['steps'] as List).first, containsPair('changed', 'Atlas'));
    });

    bridgeTest('dropdown: setValue picks the option of a closed menu', (
      t,
    ) async {
      final (b, m) = await open(t);
      final out = await b.act({
        'steps': [
          step('Plan', 'setValue', ['Team']),
        ],
      });
      expect(out['ok'], true, reason: '$out');
      expect(m.plan, 'Team');
    });

    bridgeTest('tabs: one panel at a time, named by its tab', (t) async {
      final (b, _) = await open(t);
      var snap = rows(await b.snapshot());
      expect(snap.where((c) => c['kind'] == 'tab').map((c) => c['selected']), [
        true,
        false,
        false,
      ]);
      expect(await b.query({'text': 'Person 0'}), startsWith('No match'));
      await b.act({
        'steps': [step('People', 'press')],
      });
      snap = rows(await b.snapshot());
      expect(await b.query({'text': 'Person 0'}), isNotEmpty);
      expect(snap.any((c) => c['label'] == 'Title'), false);
    });

    bridgeTest('switch: a duplicate label in two sections', (t) async {
      final (b, m) = await open(t);
      await b.act({
        'steps': [step('Alerts', 'press')],
      });
      final dup = rows(await b.snapshot())
          .where((c) => c['label'] == 'Daily summary')
          .toList();
      expect(dup.map((c) => c['section']), [
        'Alerts > Email',
        'Alerts > Slack',
      ]);
      expect(dup.map((c) => c['on']), [false, true]);
      expect(dup.every((c) => c['kind'] == 'switch'), true);

      final bare = await b.act({
        'steps': [
          step('Daily summary', 'setChecked', [true]),
        ],
      });
      expect(bare['ok'], false);
      expect(message(bare), contains('ambiguous'));
      expect(message(bare), contains('Email'));

      final named = await b.act({
        'steps': [
          step('Email > Daily summary', 'setChecked', [true]),
          step('Slack > Daily summary', 'setChecked', [false]),
        ],
      });
      expect(named['ok'], true, reason: '$named');
      expect(m.alerts, {'Email': true, 'Slack': false});
    });

    bridgeTest(
      'lazy list: a row that is not built is scrolled to, its menu used',
      (t) async {
        final (b, m) = await open(t);
        await b.act({
          'steps': [step('People', 'press')],
        });
        final list = rows(await b.snapshot())
            .firstWhere((c) => c['kind'] == 'list');
        expect(list['total'], 100);
        expect(await b.query({'text': 'Person 80'}), startsWith('No match'));

        final out = await b.act({
          'steps': [
            step('Person 80', 'press', ['Drop']),
            step('Person 81', 'press', ['Make lead']),
            step('Person 81', 'expect', ['Lead']),
          ],
        });
        expect(out['ok'], true, reason: '$out');
        expect(m.removed, ['Person 80']);
        expect(m.admins, {'Person 81'});
      },
    );

    bridgeTest('query: by text, kind and section', (t) async {
      final (b, _) = await open(t);
      var q = rows(await b.query({'text': 'plan'}));
      expect(q.single, containsPair('kind', 'combobox'));
      q = rows(await b.query({'kind': 'tab'}));
      expect(q.length, 3);
      q = rows(await b.query({'within': 'General'}));
      expect(q.map((c) => c['label']), contains('Title'));
    });

    bridgeTest('dialog: found by kind, its button pressed', (t) async {
      final (b, m) = await open(t);
      final out = await b.act({
        'steps': [
          step('Reset', 'press'),
          step('dialog', 'press', ['Erase']),
        ],
      });
      expect(out['ok'], true, reason: '$out');
      expect(m.deleted, true);
    });

    bridgeTest('allow: a refusal stops the steps with "The app refused"', (
      t,
    ) async {
      final asked = <String>[];
      final (b, m) = await open(
        t,
        allow: (a) {
          asked.add('${a.action}:${a.label}');
          return a.action != 'setValue';
        },
      );
      final out = await b.act({
        'steps': [
          step('Plan', 'expect', ['Free']),
          step('Title', 'setValue', ['Atlas']),
          step('Plan', 'expect', ['Free']),
        ],
      });
      expect(out['ok'], false);
      expect(message(out), contains('The app refused'));
      expect((out['error'] as Map)['step'], 1);
      expect(asked, ['expect:Plan', 'setValue:Title']); // asked once per step
      expect(m.name, 'Apollo');
    });

    // spec: P5.1 an obscured field reads back masked: checked by length.
    bridgeTest('obscured field: setValue succeeds, text never leaves', (
      t,
    ) async {
      const secret = 'hunter22x';
      final asked = <Map<String, Object?>>[];
      final (b, _) = await open(
        t,
        app: const SecretFixture(),
        allow: (a) {
          asked.add(a.toJson());
          return true;
        },
      );
      final out = await b.act({
        'steps': [
          step('Secret', 'setValue', [secret]),
        ],
      });
      expect(out['ok'], true, reason: '$out');
      // spec: P5.3 one hidden form everywhere; the text itself nowhere.
      const hidden = '(hidden, 9 characters)';
      final s0 = (out['steps'] as List).single as Map;
      expect(s0['changed'], hidden);
      expect(s0['diff'], contains('Secret: $hidden'));
      expect(asked.single['args'], [hidden]);
      expect('$out$asked', isNot(contains(secret)));
      // spec: P13.1 the stock field's semantics value is already masked.
      expect(await b.snapshot(), isNot(contains(secret)));
      final bad = await b.act({
        'steps': [
          step('Secret', 'expect', [secret]),
        ],
      });
      expect(bad['ok'], false);
      // A failed act keeps values (P14.3), with the hidden form (P5.3).
      expect(bad['values'], contains('Secret: $hidden'));
      expect('$bad', isNot(contains(secret)));
    });

    // spec: P5.2 any node with a selected state reports it.
    bridgeTest('selected: reported on buttons, absent without a state', (
      t,
    ) async {
      final (b, _) = await open(t, app: const SecretFixture());
      final snap = rows(await b.snapshot());
      Map<String, Object?> of(String l) =>
          snap.firstWhere((c) => c['label'] == l);
      expect(of('Day')['selected'], true);
      expect(of('Week')['selected'], false);
      expect(of('Plain').containsKey('selected'), false);
    });

    bridgeTest('a failed step names what is on screen and stops', (t) async {
      final (b, _) = await open(t);
      final out = await b.act({
        'steps': [step('Nothing like this', 'press'), step('Reset', 'press')],
      });
      expect(out['ok'], false);
      expect(message(out), contains('On screen:'));
      expect(out['steps'], isEmpty);
    });
  }

  // spec: P1.6 a frame stall gives up rather than hangs. Real time: the test
  // binding makes no frames of its own, so each wait for one times out.
  Future<Duration> stalledSnapshot(WidgetTester t, Widget app) async {
    await t.pumpWidget(app);
    final b = SemanticsBridge()..start();
    try {
      await t.pump();
      await t.pump(
        const Duration(milliseconds: 100),
      ); // tree exists; no frame is pumped from here
      final clock = Stopwatch()..start();
      final snap = await t.runAsync(() => b.snapshot());
      expect(snap, isNotEmpty);
      return clock.elapsed;
    } finally {
      b.stop();
    }
  }

  testWidgets('a frame stall gives up (about 2 s) instead of hanging', (
    t,
  ) async {
    final took = await stalledSnapshot(t, FixtureApp(model: Model()));
    expect(took.inMilliseconds, inInclusiveRange(1000, 4000));
  });

  testWidgets('a stall with an animation pending gives up after 3 s', (
    t,
  ) async {
    final took = await stalledSnapshot(t, const AnimatedFixture());
    expect(took.inMilliseconds, inInclusiveRange(2800, 5000));
  });

  // spec: P8.2 a hidden window (frames disabled) gets a frame at once, not a
  // 3 s stall. The timer plays the engine: it makes a frame only when one was
  // asked for, as the real engine does.
  testWidgets('a hidden window does not stall the default settle', (t) async {
    await t.pumpWidget(FixtureApp(model: Model()));
    final b = SemanticsBridge()..start();
    final engine = <Timer>[];
    var frames = 0;
    try {
      await t.binding.defaultBinaryMessenger.handlePlatformMessage(
        'flutter/lifecycle',
        const StringCodec().encodeMessage('AppLifecycleState.hidden'),
        (_) {},
      );
      expect(t.binding.framesEnabled, false);
      final clock = Stopwatch()..start();
      final snap = await t.runAsync(() {
        engine.add(
          Timer.periodic(const Duration(milliseconds: 10), (_) {
            if (!t.binding.hasScheduledFrame) return;
            frames++;
            t.binding.handleBeginFrame(Duration(milliseconds: frames * 16));
            t.binding.handleDrawFrame();
          }),
        );
        return b.snapshot();
      });
      expect(snap, isNotEmpty);
      expect(frames, greaterThan(0));
      expect(clock.elapsedMilliseconds, lessThan(300));
    } finally {
      for (final e in engine) {
        e.cancel();
      }
      b.stop();
    }
  });

  test('the generic layer knows nothing of the fixture screens', () {
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));
    expect(files, isNotEmpty);
    final banned = RegExp(
      r"import '(\.\./)+(test|fixtures)|package:material_ui|"
      r'Apollo|Atlas|Person|Settings|Title|Plan\b|Reset|Erase|Alerts|People|'
      r'General|Daily summary|Email|Slack|Lead|Guest|Drop\b|Make lead',
    );
    for (final f in files) {
      expect(banned.hasMatch(f.readAsStringSync()), false, reason: f.path);
    }
  });
}
