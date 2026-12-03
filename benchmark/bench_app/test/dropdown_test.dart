// spec: B1.3 the dropdown keeps its value when the tab is left and re-entered
import 'package:bench_app/main.dart';
import 'package:bench_app/settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Visibility;

void main() {
  testWidgets('visibility survives a tab round trip', (t) async {
    final s = Settings();
    await t.pumpWidget(BenchApp(settings: s));
    await t.tap(find.byType(DropdownMenu<Visibility>));
    await t.pumpAndSettle();
    await t.tap(find.text('Internal').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Notifications'));
    await t.pumpAndSettle();
    await t.tap(find.text('General'));
    await t.pumpAndSettle();
    expect(s.visibility, Visibility.internal);
    expect(find.widgetWithText(TextField, 'Internal'), findsOneWidget);
  });
}
