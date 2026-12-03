// spec: B3.5 (generic semantics bridge against BenchApp; and that it knows nothing of the screen)
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:bench_app/check.dart';
import 'package:bench_app/main.dart';
import 'package:bench_app/semantics_bridge/bridge.dart';
import 'package:bench_app/settings.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> step(String ref, String action, [List<Object?>? args]) => {
  'ref': ref,
  'action': action,
  'args': ?args,
};

Future<(SemanticsBridge, Settings)> open(WidgetTester t, {Allow? allow}) async {
  final s = Settings();
  await t.pumpWidget(BenchApp(settings: s));
  final b = SemanticsBridge(allow: allow, settle: () => t.pumpAndSettle())
    ..start();
  _open.add(b);
  await t.pumpAndSettle();
  return (b, s);
}

// The semantics handle must be released before the test ends.
void bridgeTest(String name, Future<void> Function(WidgetTester t) body) =>
    testWidgets(name, (t) async {
      try {
        await body(t);
      } finally {
        for (final b in _open) {
          b.stop();
        }
        _open.clear();
      }
    });
final _open = <SemanticsBridge>[];

void main() {
  bridgeTest('snapshot: switches carry on/off and the right section', (
    t,
  ) async {
    final (b, _) = await open(t);
    await b.act({
      'steps': [step('Notifications', 'press')],
    });
    final snap = await b.snapshot();
    final deploy = snap.where((c) => c['label'] == 'Deploy failures').toList();
    expect(deploy.map((c) => c['section']), [
      'Notifications > Email',
      'Notifications > Slack',
    ]);
    expect(deploy.map((c) => c['on']), [false, true]);
    expect(deploy.every((c) => c['kind'] == 'switch'), true);
    expect(snap.firstWhere((c) => c['label'] == 'Weekly digest')['on'], true);
  });

  bridgeTest('act: the whole task in steps, passing the check', (t) async {
    final calls = <String>[];
    final (b, s) = await open(
      t,
      allow: (a) {
        calls.add('${a.action}:${a.label}');
        return true;
      },
    );
    final out = await b.act({
      'steps': [
        step('Project name', 'setValue', ['Atlas']),
        step('Visibility', 'setValue', ['Internal']),
        step('Members', 'press'),
        step('Priya Shah', 'press', ['Make admin']),
        step('Tom Becker', 'press', ['Remove']),
        step('dialog', 'press', ['Remove']),
        step('Notifications', 'press'),
        step('Email > Deploy failures', 'setChecked', [true]),
        step('Email > Weekly digest', 'setChecked', [false]),
        step('Save', 'press'),
      ],
    });
    expect(out['ok'], true, reason: '$out');
    expect(checkSaves(s.saves), isEmpty, reason: '${s.saves}');
    expect(calls.length, 10); // allow asked once per step
  });

  bridgeTest('act: the whole task again on macOS semantics (the real target)', (
    t,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final calls = <String>[];
    final (b, s) = await open(
      t,
      allow: (a) {
        calls.add('${a.action}:${a.label}');
        return true;
      },
    );
    final out = await b.act({
      'steps': [
        step('Project name', 'setValue', ['Atlas']),
        step('Visibility', 'setValue', ['Internal']),
        step('Members', 'press'),
        step('Priya Shah', 'press', ['Make admin']),
        step('Tom Becker', 'press', ['Remove']),
        step('dialog', 'press', ['Remove']),
        step('Notifications', 'press'),
        step('Email > Deploy failures', 'setChecked', [true]),
        step('Email > Weekly digest', 'setChecked', [false]),
        step('Save', 'press'),
      ],
    });
    expect(out['ok'], true, reason: '$out');
    expect(checkSaves(s.saves), isEmpty, reason: '${s.saves}');
    expect(calls.length, 10); // allow asked once per step
  });

  bridgeTest('act: an ambiguous label fails and names the sections', (t) async {
    final (b, _) = await open(t);
    await b.act({
      'steps': [step('Notifications', 'press')],
    });
    final out = await b.act({
      'steps': [
        step('Deploy failures', 'setChecked', [true]),
      ],
    });
    expect(out['ok'], false);
    expect(((out['error'] as Map)['message'] as String), contains('ambiguous'));
  });

  bridgeTest('act: allow can refuse', (t) async {
    final (b, s) = await open(t, allow: (a) => false);
    final out = await b.act({
      'steps': [
        step('Project name', 'setValue', ['Atlas']),
      ],
    });
    expect(out['ok'], false);
    expect(s.name, 'Apollo');
  });

  test('the generic layer knows nothing of this screen', () {
    final dir = Directory('lib/semantics_bridge');
    final files = dir.listSync().whereType<File>().where(
      (f) => f.path.endsWith('.dart'),
    );
    expect(files, isNotEmpty);
    final banned = RegExp(
      r"import '(\.\./)+(settings|screen|check|main)\.dart'|bridge/registry|"
      r"Apollo|Atlas|Priya|Tom Becker|Deploy|Digest|Mentions|Visibility|Email|Slack|Notifications|Members|"
      r"Make admin|Project|Save\b|Remove",
    );
    for (final f in files) {
      expect(banned.hasMatch(f.readAsStringSync()), false, reason: f.path);
    }
  });
}
