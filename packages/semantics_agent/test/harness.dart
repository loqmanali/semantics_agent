// spec: P1.6 the bridge test harness: a bridge over a fixture app, run per platform.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:semantics_agent/src/bridge.dart';

import 'fixtures.dart';

Map<String, Object?> step(String ref, String action, [List<Object?>? args]) => {
  'ref': ref,
  'action': action,
  'args': ?args,
};

final _open = <SemanticsBridge>[];

Future<(SemanticsBridge, Model)> open(
  WidgetTester t, {
  Allow? allow,
  Widget? app,
}) async {
  final m = Model();
  await t.pumpWidget(app ?? FixtureApp(model: m));
  final b = SemanticsBridge(allow: allow, settle: () => t.pumpAndSettle())
    ..start();
  _open.add(b);
  await t.pumpAndSettle();
  return (b, m);
}

// The prototype's real target was macOS semantics; the fixtures run on three platforms.
TargetPlatform? testPlatform;

// The semantics handle must be released before the test ends.
void bridgeTest(String name, Future<void> Function(WidgetTester t) body) {
  final platform = testPlatform;
  testWidgets('$name [${platform?.name}]', (t) async {
    debugDefaultTargetPlatformOverride = platform;
    try {
      await body(t);
    } finally {
      debugDefaultTargetPlatformOverride = null;
      for (final b in _open) {
        b.stop();
      }
      _open.clear();
    }
  });
}

String message(Map<String, Object?> out) =>
    (out['error'] as Map)['message'] as String;

/// spec: P14.1 reads one snapshot line back into its fields, so assertions
/// stay exact: ref, kind, label, each key=value (quoted text decoded, true,
/// false and numbers as such), and actions when the line shows them.
Map<String, Object?> parse(String line) {
  final out = <String, Object?>{};
  var rest = line;
  String take(String pattern) {
    final m = RegExp(pattern).matchAsPrefix(rest);
    if (m == null) throw FormatException('Cannot read "$rest" in: $line');
    rest = rest.substring(m.end).trimLeft();
    return m.group(1)!;
  }

  const quoted = r'("(?:[^"\\]|\\.)*")';
  out['ref'] = take(r'(\S+)');
  out['kind'] = take(r'(\S+)');
  if (rest.startsWith('"')) out['label'] = jsonDecode(take(quoted));
  while (rest.isNotEmpty) {
    if (rest.startsWith('[')) {
      final a = take(r'\[([^\]]*)\]');
      out['actions'] = a.isEmpty ? <String>[] : a.split(', ');
      continue;
    }
    final key = take(r'(\w+)=');
    out[key] = rest.startsWith('"')
        ? jsonDecode(take(quoted))
        : rest.startsWith('(')
        ? take(r'(\([^)]*\))')
        : switch (take(r'(\S+)')) {
            'true' => true,
            'false' => false,
            final v => int.tryParse(v) ?? v,
          };
  }
  return out;
}

/// The components in a snapshot or query text, parsed; a `more: N` line is
/// left out.
List<Map<String, Object?>> rows(String text) => [
  for (final l in text.split('\n'))
    if (l.isNotEmpty && !l.startsWith('more: ')) parse(l),
];
