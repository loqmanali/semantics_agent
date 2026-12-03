import 'package:flutter/widgets.dart';
import 'package:semantics_agent/semantics_agent.dart';

void main() {
  // The one install line. It does nothing in release builds.
  SemanticsAgent.install();
  // Optional: veto any step before it runs.
  // SemanticsAgent.install(allow: (action) => action.label != 'Delete account');
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) => const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(child: Text('Hello')),
      );
}
