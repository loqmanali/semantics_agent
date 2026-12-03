// spec: B2.1, B2.3 (task doable through the default widgets)
import 'package:bench_app/check.dart';
import 'package:bench_app/main.dart';
import 'package:bench_app/settings.dart';
import 'package:material_ui/material_ui.dart' hide Visibility;
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('full task through the UI passes the check', (t) async {
    final s = Settings();
    await t.pumpWidget(BenchApp(settings: s));

    await t.enterText(find.widgetWithText(TextField, 'Project name'), 'Atlas');
    await t.tap(find.byType(DropdownMenu<Visibility>));
    await t.pumpAndSettle();
    await t.tap(find.text('Internal').last);
    await t.pumpAndSettle();

    await t.tap(find.text('Members'));
    await t.pumpAndSettle();
    final list = find.byType(Scrollable).last;
    Future<void> menuFor(String name, String item) async {
      await t.scrollUntilVisible(find.text(name), 100, scrollable: list);
      await t.tap(
        find.descendant(
          of: find.widgetWithText(ListTile, name),
          matching: find.byType(PopupMenuButton<String>),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text(item).last);
      await t.pumpAndSettle();
    }

    await menuFor('Priya Shah', 'Make admin');
    await menuFor('Tom Becker', 'Remove');
    expect(find.text('Remove Tom Becker?'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Remove'));
    await t.pumpAndSettle();

    await t.tap(find.text('Notifications'));
    await t.pumpAndSettle();
    // First "Deploy failures" / "Weekly digest" belong to the Email section.
    await t.tap(find.text('Deploy failures').first);
    await t.tap(find.text('Weekly digest'));
    await t.pumpAndSettle();

    await t.tap(find.widgetWithText(FilledButton, 'Save'));
    await t.pumpAndSettle();
    expect(find.text('Saved'), findsOneWidget);
    expect(checkSaves(s.saves), isEmpty);
  });

  testWidgets('member list needs scrolling at the default test size', (
    t,
  ) async {
    await t.pumpWidget(BenchApp(settings: Settings()));
    await t.tap(find.text('Members'));
    await t.pumpAndSettle();
    expect(find.text('Yusuf Demir'), findsNothing); // built lazily, off screen
  });
}
