// spec: P2.2 (tool names), P2.3 (clear errors without an app)
import 'package:dart_mcp/client.dart';
import 'package:semantics_agent_mcp/semantics_agent_mcp.dart';
import 'package:stream_channel/stream_channel.dart';
import 'package:test/test.dart';

Future<ServerConnection> connectClient() async {
  final controller = StreamChannelController<String>();
  SemanticsAgentServer(controller.local);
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

void main() {
  test('lists connect, snapshot, query, act and disconnect', () async {
    final server = await connectClient();
    final names = (await server.listTools()).tools.map((t) => t.name);
    expect(
      names,
      unorderedEquals(['connect', 'snapshot', 'query', 'act', 'disconnect']),
    );
  });

  test('snapshot, query and act say they are not connected', () async {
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
      expect(textOf(r), contains('Not connected'), reason: name);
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
    expect(textOf(r), contains('Not connected')); // got past validation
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
