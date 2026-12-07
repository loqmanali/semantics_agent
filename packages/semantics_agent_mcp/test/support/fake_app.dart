// spec: P13.2, P14.1 a Dart program that registers the package's two
// extensions and answers every tool with the same two-line screen, in the
// shape the real extension uses for snapshot and query (plain text). Each
// invoke prints "invoke <tool>", so a test sees what reached the app.
// Run with --enable-vm-service=0.
import 'dart:convert';
import 'dart:developer';

const screen = 'n1 header "Top"\nn2 button "Save"';

Future<void> main() async {
  ServiceExtensionResponse reply() =>
      ServiceExtensionResponse.result(jsonEncode({'text': screen}));
  registerExtension('ext.semantics_agent.snapshot', (_, _) async => reply());
  registerExtension('ext.semantics_agent.invoke', (_, params) async {
    print('invoke ${params['tool']}');
    return reply();
  });
  await Future<void>.delayed(const Duration(minutes: 5));
}
