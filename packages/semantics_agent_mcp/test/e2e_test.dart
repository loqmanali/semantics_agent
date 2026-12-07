// spec: P2.4, P13.5 the server against a real app: example/ launched with
// `flutter run -d macos`, driven over MCP stdio. Slow (builds the app).
// Run: tool/e2e.sh   (needs `flutter` on PATH, or FLUTTER=/path/to/flutter)
@Tags(['slow'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_mcp/client.dart';
import 'package:dart_mcp/stdio.dart';
import 'package:test/test.dart';

final _flutter = Platform.environment['FLUTTER'] ?? 'flutter';
final _example = Directory('../../example').absolute.path;

String textOf(CallToolResult r) => (r.content.single as TextContent).text;

void main() {
  Process? app;
  Process? server;

  tearDownAll(() async {
    server?.kill();
    if (app != null) {
      app!.stdin.writeln('q'); // flutter run's own "quit": stops the app too
      await app!.exitCode.timeout(
        const Duration(seconds: 20),
        onTimeout: () {
          app!.kill();
          return -1;
        },
      );
    }
    final left = await Process.run('pgrep', ['-f', 'semantics_agent_example']);
    expect(
      left.stdout.toString().trim(),
      isEmpty,
      reason: 'processes left behind',
    );
  });

  test('auto-connect, snapshot and act drive the example app', () async {
    // 1. Launch the app and read the VM service address from its output.
    app = await Process.start(_flutter, [
      'run',
      '-d',
      'macos',
    ], workingDirectory: _example);
    final uri = Completer<String>();
    final lines = <String>[];
    app!.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((
      l,
    ) {
      lines.add(l);
      final m = RegExp(r'Dart VM Service .*available at: (\S+)').firstMatch(l);
      if (m != null && !uri.isCompleted) uri.complete(m.group(1)!);
    });
    app!.stderr.drain<void>();
    final vmUri = await uri.future.timeout(
      const Duration(minutes: 8),
      onTimeout: () =>
          throw StateError('no VM service address in:\n${lines.join('\n')}'),
    );
    print('[e2e] VM service: $vmUri');

    // 2. Start the MCP server and talk to it over stdio.
    server = await Process.start(Platform.resolvedExecutable, [
      'run',
      'bin/semantics_agent_mcp.dart',
    ]);
    server!.stderr.drain<void>();
    final client = MCPClient(Implementation(name: 'e2e', version: '0'));
    final conn = client.connectServer(
      stdioChannel(input: server!.stdout, output: server!.stdin),
    );
    await conn.initialize(
      InitializeRequest(
        protocolVersion: ProtocolVersion.latestSupported,
        capabilities: client.capabilities,
        clientInfo: client.implementation,
      ),
    );
    conn.notifyInitialized();
    print('[e2e] initialized');

    final names = (await conn.listTools()).tools.map((t) => t.name).toList();
    print('[e2e] tools/list: $names');
    expect(names, unorderedEquals(['connect', 'snapshot', 'query', 'act']));

    // spec: P13.2, P13.5 no connect: the first call is a snapshot, and it
    // connects by itself. Other apps with the extension may be running on
    // this machine; then it must refuse and list ours among them, and only
    // then is ours picked with connect and its uri.
    final port = Uri.parse(vmUri).port;
    var snap = await conn.callTool(CallToolRequest(name: 'snapshot'));
    final hello = textOf(snap).split('\n').first;
    print('[e2e] first snapshot, first line: $hello');
    final several = snap.isError == true;
    if (several) {
      print('[e2e] several apps running: P13.2 one-app path NOT exercised');
      expect(textOf(snap), contains('connected to none'));
      expect(textOf(snap), contains(':$port/'));
      final picked = await conn.callTool(
        CallToolRequest(name: 'connect', arguments: {'uri': vmUri}),
      );
      expect(picked.isError, isNot(true));
      snap = await conn.callTool(CallToolRequest(name: 'snapshot'));
    } else {
      expect(hello, startsWith('Connected to '));
      expect(hello, contains(':$port/'));
    }
    // spec: P14.5 the size of the snapshot text the agent reads, without the
    // line that says it connected.
    final body = textOf(snap)
        .replaceFirst(RegExp(r'^(Re)?[Cc]onnected to [^\n]*\n'), '');
    print('[e2e] snapshot size: ${body.length} characters');
    // spec: P14.1 one plain line per component, not a JSON string.
    final shown = body.split('\n');
    for (final l in shown) {
      print('[e2e] snapshot: $l');
    }
    for (final want in [
      r'textField "Your name" value="World" section="Example"',
      r'switch "Loud" section="Example" on=false',
      r'button "Tap me" section="Example"',
    ]) {
      expect(shown, contains(matches('^n\\d+ ${RegExp.escape(want)}\$')));
    }

    final act = await conn.callTool(
      CallToolRequest(
        name: 'act',
        arguments: {
          'steps': [
            {
              'ref': 'Loud',
              'action': 'setChecked',
              'args': [true],
            },
            {
              'ref': 'Your name',
              'action': 'setValue',
              'args': ['Agent'],
            },
            {'ref': 'Tap me', 'action': 'press'},
          ],
        },
      ),
    );
    print('[e2e] act: ${textOf(act)}');
    final result = jsonDecode(textOf(act)) as Map;
    expect(result['ok'], true);
    // spec: P14.3 no values on success; each step says what it changed.
    expect(result.containsKey('values'), false);
    final steps = (result['steps'] as List).cast<Map>();
    expect(steps[0]['diff'], contains('Loud: true'));
    expect(steps[1]['changed'], 'Agent');

    // P2.3: an app without the extension (here a bare Dart program).
    final bare = await Process.start(Platform.resolvedExecutable, [
      '--enable-vm-service=0',
      'test/support/bare_app.dart',
    ]);
    addTearDown(bare.kill);
    final bareUri = Completer<String>();
    bare.stderr.drain<void>();
    bare.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((
      l,
    ) {
      final m = RegExp(r'listening on (\S+)').firstMatch(l);
      if (m != null && !bareUri.isCompleted) bareUri.complete(m.group(1)!);
    });
    final missing = await conn.callTool(
      CallToolRequest(
        name: 'connect',
        arguments: {
          'uri': await bareUri.future.timeout(const Duration(seconds: 30)),
        },
      ),
    );
    print('[e2e] connect to an app without the extension: ${textOf(missing)}');
    expect(missing.isError, true);
    expect(textOf(missing), contains('did not call SemanticsAgent.install()'));
    bare.kill();

    // P2.3: the app exits under a live connection. The failed connect above
    // dropped the connection; the next call connects again by itself.
    final back = several
        ? await conn.callTool(
            CallToolRequest(name: 'connect', arguments: {'uri': vmUri}),
          )
        : await conn.callTool(CallToolRequest(name: 'snapshot'));
    print('[e2e] back on the example app: ${textOf(back).split('\n').first}');
    expect(back.isError, isNot(true));
    app!.stdin.writeln('q');
    await app!.exitCode.timeout(const Duration(seconds: 30));
    final gone = await conn.callTool(CallToolRequest(name: 'snapshot'));
    print('[e2e] snapshot after the app exited: ${textOf(gone)}');
    expect(gone.isError, true);
    expect(textOf(gone), contains('stopped responding'));

    await client.shutdown();
  }, timeout: const Timeout(Duration(minutes: 12)));
}
