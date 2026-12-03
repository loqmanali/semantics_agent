// spec: P2.4 a tiny app with a few controls, driven by the end-to-end test.
import 'package:material_ui/material_ui.dart';
import 'package:semantics_agent/semantics_agent.dart';

void main() {
  SemanticsAgent.install(); // the one install line; no-op in release builds
  runApp(const ExampleApp());
}

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) =>
      const MaterialApp(title: 'Example', home: HomePage());
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _name = TextEditingController(text: 'World');
  bool _loud = false;
  int _taps = 0;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hello = 'Hello, ${_name.text}${_loud ? '!' : '.'}';
    return Scaffold(
      appBar: AppBar(title: const Text('Example')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Your name'),
              onChanged: (_) => setState(() {}),
            ),
            SwitchListTile(
              title: const Text('Loud'),
              value: _loud,
              onChanged: (v) => setState(() => _loud = v),
            ),
            FilledButton(
              onPressed: () => setState(() => _taps++),
              child: const Text('Tap me'),
            ),
            const SizedBox(height: 16),
            Text(hello),
            Text('Taps: $_taps'),
          ],
        ),
      ),
    );
  }
}
