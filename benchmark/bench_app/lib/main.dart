// spec: B1.1, B1.2, B1.8, B3 (the arm is chosen at build time; only that arm's code runs)
import 'package:flutter/foundation.dart';
import 'package:marionette_flutter/marionette_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:semantics_agent/semantics_agent.dart';
import 'package:tapir/tapir.dart';

import 'bridge/extension.dart';
import 'bridge/registry.dart';
import 'screen.dart';
import 'semantics_bridge/bridge.dart' as sem;
import 'semantics_bridge/extension.dart';
import 'settings.dart';

const arm = String.fromEnvironment('BENCH_ARM');

void main() {
  final settings = Settings();
  switch (arm) {
    case 'marionette': // spec: B3.1
      MarionetteBinding.ensureInitialized();
    case 'tapir': // spec: B3.2
      WidgetsFlutterBinding.ensureInitialized();
      if (!kReleaseMode) TapirPlugin.install();
    case 'bridge': // spec: B3.3
      WidgetsFlutterBinding.ensureInitialized();
      // App-level change guard: sees every change's source and may cancel it.
      settings.guard = (key, value, details) {
        if (details.source == ChangeSource.agent) {
          debugPrint('bench-agent-change: $key=$value');
        }
      };
      // App-level allow: logs every request, answers yes in the benchmark.
      registerBridge(
        Bridge(
          settings,
          allow: (action) {
            debugPrint('bench-allow: ${action.toJson()}');
            return true;
          },
        ),
      );
    case 'package': // spec: P12.1 the published semantics_agent, one install line
      WidgetsFlutterBinding.ensureInitialized();
      SemanticsAgent.install();
    case 'semantics': // spec: B3.5
      WidgetsFlutterBinding.ensureInitialized();
      registerSemanticsBridge(
        sem.SemanticsBridge(
          allow: (a) {
            debugPrint('bench-allow: ${a.toJson()}');
            return true;
          },
        ),
      );
  }
  runApp(BenchApp(settings: settings));
}

class BenchApp extends StatelessWidget {
  const BenchApp({super.key, this.settings});
  final Settings? settings;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Project settings',
    theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.indigo),
    home: SettingsScreen(settings: settings ?? Settings()),
  );
}
