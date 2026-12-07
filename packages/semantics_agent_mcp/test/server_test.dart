// spec: P2.2 (tool names), P2.3 (clear errors without an app), P13.2-P13.5
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_mcp/client.dart';
import 'package:semantics_agent_mcp/semantics_agent_mcp.dart';
import 'package:semantics_agent_mcp/src/discover.dart';
import 'package:stream_channel/stream_channel.dart';
import 'package:test/test.dart';

// Discovery is injected: these tests never see what runs on this machine.
Future<ServerConnection> connectClient({List<FoundApp> apps = const []}) async {
  final controller = StreamChannelController<String>();
  SemanticsAgentServer(controller.local, discover: (_) async => apps);
  final client = MCPClient(Implementation(name: 'test', version: '0'));
  final server = client.connectServer(controller.foreign);
  await server.initialize(
    InitializeRequest(
      protocolVersion: ProtocolVersion.latestSupported,
      capabilities: client.capabilities,
      clientInfo: client.implementation,
    ),
  );
  server.notifyInitialized();
  return server;
}

String textOf(CallToolResult r) => (r.content.single as TextContent).text;

/// Waits (up to 10 s) for [done]: output from another process comes late.
Future<void> waitFor(bool Function() done) async {
  for (var i = 0; i < 200 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  expect(done(), true, reason: 'timed out waiting');
}

/// Starts test/support/fake_app.dart: the process, the app as found, and
/// every line it prints (one `invoke <tool>` per call that reached it).
Future<(Process, FoundApp, List<String>)> fakeApp(String name) async {
  final p = await Process.start(Platform.resolvedExecutable, [
    '--enable-vm-service=0',
    'test/support/fake_app.dart',
  ]);
  addTearDown(p.kill);
  p.stderr.drain<void>();
  final lines = <String>[];
  final uri = Completer<String>();
  p.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((l) {
    lines.add(l);
    final m = RegExp(r'listening on (\S+)').firstMatch(l);
    if (m != null && !uri.isCompleted) uri.complete(m.group(1)!);
  });
  final ws = webSocketUri(
    await uri.future.timeout(const Duration(seconds: 30)),
  );
  return (p, FoundApp('/w/$name', ws, name), lines);
}

/// Connects [server] to a first fake app, stops it and starts a second one
/// in [apps]: the next call reconnects. Returns the second app's lines.
Future<List<String>> loseAndReplace(
  ServerConnection server,
  List<FoundApp> apps,
) async {
  final (first, app, _) = await fakeApp('first');
  apps.add(app);
  final r = await server.callTool(CallToolRequest(name: 'snapshot'));
  expect(r.isError, isNot(true), reason: textOf(r));
  first.kill();
  await first.exitCode;
  final (_, second, lines) = await fakeApp('second');
  apps[0] = second;
  return lines;
}

/// Calls [request] after the app went away. The first call may be the one
/// that finds the old app gone; then it is made again.
Future<CallToolResult> callAfterLoss(
  ServerConnection server,
  CallToolRequest request,
) async {
  final r = await server.callTool(request);
  return textOf(r).contains('stopped responding')
      ? server.callTool(request)
      : r;
}

void main() {
  // spec: P13.3 no disconnect tool.
  test('lists connect, snapshot, query and act', () async {
    final server = await connectClient();
    final names = (await server.listTools()).tools.map((t) => t.name);
    expect(names, unorderedEquals(['connect', 'snapshot', 'query', 'act']));
  });

  // spec: P13.2, P13.5 no app running: the clear error.
  test('snapshot, query and act with no app running say so', () async {
    final server = await connectClient();
    for (final (name, args) in [
      ('snapshot', <String, Object?>{}),
      ('query', {'text': 'x'}),
      ('act', {'steps': <Object?>[]}),
    ]) {
      final r = await server.callTool(
        CallToolRequest(name: name, arguments: args),
      );
      expect(r.isError, true, reason: name);
      expect(textOf(r), contains('No running app'), reason: name);
    }
  });

  test('act accepts the steps its schema describes', () async {
    final server = await connectClient();
    final r = await server.callTool(
      CallToolRequest(
        name: 'act',
        arguments: {
          'steps': [
            {
              'ref': 'Go',
              'action': 'setChecked',
              'args': [true],
            },
          ],
        },
      ),
    );
    expect(textOf(r), contains('No running app')); // got past validation
  });

  // spec: P13.2, P13.5 several apps: connect to none, list them.
  test('snapshot with several apps connects to none and lists them', () async {
    final server = await connectClient(
      apps: const [
        FoundApp('/w/a', 'ws://127.0.0.1:1/a=/ws', 'A'),
        FoundApp('/w/b', 'ws://127.0.0.1:2/b=/ws', null),
      ],
    );
    for (final name in ['snapshot', 'connect']) {
      final r = await server.callTool(CallToolRequest(name: name));
      expect(r.isError, true, reason: name);
      expect(textOf(r), contains('Found 2 apps and connected to none'));
      expect(
        textOf(r),
        contains('- A, workspace /w/a, address ws://127.0.0.1:1/a=/ws'),
      );
      expect(
        textOf(r),
        contains('- workspace /w/b, address ws://127.0.0.1:2/b=/ws'),
      );
    }
  });

  // spec: P13.2, P13.5 one app: it connects to it (here an address that
  // answers nothing, so the attempt itself is what shows).
  test('snapshot with one app tries to connect to it', () async {
    final server = await connectClient(
      apps: const [FoundApp('/w/a', 'ws://127.0.0.1:1/a=/ws', 'A')],
    );
    final r = await server.callTool(CallToolRequest(name: 'snapshot'));
    expect(r.isError, true);
    expect(
      textOf(r),
      contains('Cannot reach the app at ws://127.0.0.1:1/a=/ws'),
    );
  });

  // spec: P13.2 one app: connected, the call goes on; after the app is gone
  // and another runs, the call says it reconnected.
  test('snapshot connects by itself, and says when it reconnected', () async {
    final (_, app, _) = await fakeApp('only');
    final server = await connectClient(apps: [app]);
    final r = await server.callTool(CallToolRequest(name: 'snapshot'));
    expect(r.isError, isNot(true), reason: textOf(r));
    // spec: P14.1 the app's lines reach the agent as they are.
    expect(textOf(r), 'Connected to $app.\nn1 header "Top"\nn2 button "Save"');

    final again = await server.callTool(CallToolRequest(name: 'snapshot'));
    expect(textOf(again), 'n1 header "Top"\nn2 button "Save"'); // no line now

    final apps = <FoundApp>[];
    final other = await connectClient(apps: apps);
    await loseAndReplace(other, apps);
    final next = await callAfterLoss(other, CallToolRequest(name: 'snapshot'));
    expect(
      textOf(next).split('\n').first,
      'Reconnected to ${apps.single}; refs from before are no longer valid.',
    );
  });

  // spec: P13.2 an act that names refs from before a restart is not sent:
  // a ref like n12 may name another component in the new run.
  test('after a reconnect, act with old nNN refs does nothing', () async {
    final apps = <FoundApp>[];
    final server = await connectClient(apps: apps);
    final lines = await loseAndReplace(server, apps);
    final act = CallToolRequest(
      name: 'act',
      arguments: {
        'steps': [
          {'ref': 'Save', 'action': 'press'},
          {'ref': ' N12 ', 'action': 'press'},
        ],
      },
    );
    final r = await callAfterLoss(server, act);
    expect(r.isError, true, reason: textOf(r));
    expect(textOf(r).split('\n'), [
      'Reconnected to ${apps.single}; refs from before are no longer valid.',
      'Nothing was done: this act names refs (nNN) from before the restart. '
          'Take a snapshot, or name components by label.',
    ]);
    // Connected now: a label-only act goes through, and is the first invoke
    // the new app sees.
    final ok = await server.callTool(
      CallToolRequest(
        name: 'act',
        arguments: {
          'steps': [
            {'ref': 'Save', 'action': 'press'},
          ],
        },
      ),
    );
    expect(ok.isError, isNot(true), reason: textOf(ok));
    await waitFor(() => lines.contains('invoke act'));
    expect(lines.where((l) => l.startsWith('invoke')), ['invoke act']);
  });

  // spec: P13.2 labels and paths are not refs: they go through on reconnect.
  test('after a reconnect, act with labels only is sent', () async {
    final apps = <FoundApp>[];
    final server = await connectClient(apps: apps);
    final lines = await loseAndReplace(server, apps);
    final r = await callAfterLoss(
      server,
      CallToolRequest(
        name: 'act',
        arguments: {
          'steps': [
            {'ref': 'Billing > n12x', 'action': 'press'},
          ],
        },
      ),
    );
    expect(r.isError, isNot(true), reason: textOf(r));
    expect(textOf(r), startsWith('Reconnected to '));
    await waitFor(() => lines.contains('invoke act'));
  });

  test('connect to nothing says it cannot reach the app', () async {
    final server = await connectClient();
    final r = await server.callTool(
      CallToolRequest(
        name: 'connect',
        arguments: {'uri': 'http://127.0.0.1:1/x=/'},
      ),
    );
    expect(r.isError, true);
    expect(textOf(r), contains('Cannot reach the app'));
  });

  test('connect with a bad address says what to use', () async {
    final server = await connectClient();
    final r = await server.callTool(
      CallToolRequest(name: 'connect', arguments: {'uri': 'nonsense'}),
    );
    expect(r.isError, true);
    expect(textOf(r), contains('Not a VM service address'));
  });

  test('http and ws addresses become the websocket address', () {
    expect(
      webSocketUri('http://127.0.0.1:5000/abc=/'),
      'ws://127.0.0.1:5000/abc=/ws',
    );
    expect(
      webSocketUri('ws://127.0.0.1:5000/abc=/ws'),
      'ws://127.0.0.1:5000/abc=/ws',
    );
    expect(
      webSocketUri('ws://127.0.0.1:5000/abc=/'),
      'ws://127.0.0.1:5000/abc=/ws',
    );
    expect(webSocketUri('https://h:1/t'), 'wss://h:1/t/ws');
  });
}
