// spec: P13.2 a Dart program that registers the package's two extensions and
// answers every tool with an empty screen, for the auto-connect tests. Each
// invoke prints "invoke <tool>", so a test sees what reached the app.
// Run with --enable-vm-service=0.
import 'dart:convert';
import 'dart:developer';

Future<void> main() async {
  ServiceExtensionResponse reply(Object? out) =>
      ServiceExtensionResponse.result(jsonEncode({'text': jsonEncode(out)}));
  registerExtension('ext.semantics_agent.snapshot', (_, _) async => reply([]));
  registerExtension('ext.semantics_agent.invoke', (_, params) async {
    print('invoke ${params['tool']}');
    return reply({'components': []});
  });
  await Future<void>.delayed(const Duration(minutes: 5));
}
