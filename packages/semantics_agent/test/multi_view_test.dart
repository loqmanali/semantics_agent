// spec: P1.5 every render view is read, and listed by view.
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:semantics_agent/src/bridge.dart';

import 'harness.dart';

// Like the framework's own multi-view tests: a second view that the engine
// never sees.
class _SecondView extends TestFlutterView {
  _SecondView(FlutterView view)
    : super(
        view: view,
        platformDispatcher: view.platformDispatcher as TestPlatformDispatcher,
        display: view.display as TestDisplay,
      );

  @override
  final int viewId = 100;

  @override
  void render(Scene scene, {Size? size}) {}

  @override
  void updateSemantics(SemanticsUpdate update) {}
}

Widget _button(String label, VoidCallback onTap) => Directionality(
  textDirection: TextDirection.ltr,
  child: Semantics(
    button: true,
    label: label,
    onTap: onTap,
    child: const SizedBox(width: 100, height: 40),
  ),
);

void main() {
  testWidgets('two views are listed by view and acted on in the right one', (
    t,
  ) async {
    final pressed = <String>[];
    await t.pumpWidget(
      ViewCollection(
        views: [
          View(view: t.view, child: _button('Left', () => pressed.add('Left'))),
          View(
            view: _SecondView(t.view),
            child: _button('Right', () => pressed.add('Right')),
          ),
        ],
      ),
      wrapWithView: false,
    );
    final b = SemanticsBridge(settle: () => t.pumpAndSettle())..start();
    try {
      await t.pumpAndSettle();
      final snap = rows(await b.snapshot());
      expect(snap.map((c) => c['label']), ['Left', 'Right']);
      expect(snap.map((c) => c['view']).toSet().length, 2);
      final out = await b.act({
        'steps': [
          {'ref': 'Right', 'action': 'press'},
          {'ref': 'Left', 'action': 'press'},
        ],
      });
      expect(out['ok'], true, reason: '$out');
      expect(pressed, ['Right', 'Left']);
    } finally {
      b.stop();
    }
  });
}
