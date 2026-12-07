// spec: P1.6 the bridge test harness: a bridge over a fixture app, run per platform.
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
