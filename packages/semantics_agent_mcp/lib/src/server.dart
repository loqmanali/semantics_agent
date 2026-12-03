// spec: P2.1 (MCP over stdio), P2.2 (tools), P2.3 (clear errors)
import 'dart:async';
import 'dart:convert';

import 'package:dart_mcp/server.dart';
import 'package:vm_service/vm_service.dart';
import 'package:vm_service/vm_service_io.dart';

import 'discover.dart';
import 'tools.dart';

const _invoke = 'ext.semantics_agent.invoke';
const _probe = 'ext.semantics_agent.snapshot';

/// How long one call may take. An act with many scrolls is slow but finite;
/// each wait for a frame already gives up after 3 s inside the app.
const callTimeout = Duration(seconds: 120);

/// Turns what `flutter run` prints (http://host:port/token/) or a ws:// address
/// into the websocket address of the VM service.
String webSocketUri(String uri) {
  final u = Uri.parse(uri.trim());
  if (!const {'http', 'https', 'ws', 'wss'}.contains(u.scheme)) {
    throw FormatException(
      'Not a VM service address: "$uri". Use the ws:// or http:// address `flutter run` prints.',
    );
  }
  final path = u.path.endsWith('/ws')
      ? u.path
      : '${u.path.endsWith('/') ? u.path.substring(0, u.path.length - 1) : u.path}/ws';
  return u
      .replace(
        scheme: u.scheme.startsWith('http')
            ? 'ws${u.scheme.substring(4)}'
            : u.scheme,
        path: path,
      )
      .toString();
}

/// The failure a tool reports to the agent, in words.
class _Report implements Exception {
  _Report(this.message);
  final String message;
}

base class SemanticsAgentServer extends MCPServer with ToolsSupport {
  SemanticsAgentServer(super.channel)
    : super.fromStreamChannel(
        implementation: Implementation(
          name: 'semantics_agent_mcp',
          version: '0.1.4',
        ),
        instructions:
            'Drives a running Flutter app. Call connect first, then snapshot, '
            'query and act. connect finds the app by itself when exactly one '
            'is running; if it lists several, call it again with the uri of '
            'the one you want.',
      ) {
    registerTool(connectTool, _connect);
    registerTool(disconnectTool, _disconnect);
    registerTool(snapshotTool, (r) => _call('snapshot', r));
    registerTool(queryTool, (r) => _call('query', r));
    registerTool(actTool, (r) => _call('act', r));
  }

  VmService? _vm;
  String? _lost; // why the last connection ended, if the app ended it

  CallToolResult _text(String text, {bool error = false}) => CallToolResult(
    content: [TextContent(text: text)],
    isError: error ? true : null,
  );

  Future<void> _drop() async {
    final vm = _vm;
    _vm = null;
    try {
      await vm?.dispose();
    } catch (_) {}
  }

  @override
  Future<void> shutdown() async {
    await _drop();
    await super.shutdown();
  }

  /// The isolate that registered the extensions, or null.
  Future<String?> _isolate(VmService vm) async {
    for (final ref in (await vm.getVM()).isolates ?? <IsolateRef>[]) {
      final iso = await vm.getIsolate(ref.id!);
      if (iso.extensionRPCs?.contains(_probe) ?? false) return ref.id;
    }
    return null;
  }

  Future<CallToolResult> _connect(CallToolRequest request) async {
    final String ws;
    String? which; // spec: P7.3 set when the app was found, not given
    final given = request.arguments?['uri'];
    if (given == null) {
      final apps = await discoverApps((vm) async => await _isolate(vm) != null);
      if (apps.isEmpty) {
        return _text(
          'No running app with SemanticsAgent.install() found. Start it with '
          '`flutter run` (debug or profile) with SemanticsAgent.install() '
          'before runApp, or pass the uri `flutter run` prints.',
          error: true,
        );
      }
      if (apps.length > 1) {
        return _text(
          'Found ${apps.length} apps and connected to none, because act '
          'presses real buttons. Call connect again with the uri of the one '
          'you want:\n${apps.map((a) => '- $a').join('\n')}',
          error: true,
        );
      }
      ws = apps.single.uri;
      which = '${apps.single}';
    } else {
      try {
        ws = webSocketUri('$given');
      } on FormatException catch (e) {
        return _text(e.message, error: true);
      }
    }
    await _drop();
    _lost = null;
    final VmService vm;
    try {
      vm = await vmServiceConnectUri(ws).timeout(const Duration(seconds: 10));
    } catch (e) {
      return _text(
        'Cannot reach the app at $ws ($e). Is it still running? '
        '`flutter run` prints a new address on every start.',
        error: true,
      );
    }
    // The extension is registered by main(); right after launch it may not be there yet.
    String? isolate;
    for (var i = 0; i < 10 && isolate == null; i++) {
      isolate = await _isolate(vm);
      if (isolate == null) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }
    if (isolate == null) {
      await vm.dispose();
      return _text(
        'Connected, but no isolate has $_probe: the app did not call '
        'SemanticsAgent.install() in main(), or it is a release build.',
        error: true,
      );
    }
    _vm = vm;
    unawaited(
      vm.onDone.then((_) {
        if (identical(_vm, vm)) {
          _vm = null;
          _lost = _stopped('the connection closed');
        }
      }),
    );
    return _text(
      which == null
          ? 'Connected to isolate $isolate.'
          : 'Connected to isolate $isolate. App: $which.',
    );
  }

  static String _stopped(String why) =>
      'The app stopped responding ($why). It probably exited or restarted; '
      'connect again with its new address.';

  Future<CallToolResult> _disconnect(CallToolRequest request) async {
    _lost = null;
    final was = _vm != null;
    await _drop();
    return _text(was ? 'Disconnected.' : 'Was not connected.');
  }

  Future<CallToolResult> _call(String tool, CallToolRequest request) async {
    final vm = _vm;
    if (vm == null) {
      if (_lost != null) return _text(_lost!, error: true);
      return _text(
        'Not connected to an app. Call connect with the VM service address '
        '`flutter run` printed.',
        error: true,
      );
    }
    try {
      final isolate = await _isolate(vm).timeout(callTimeout);
      if (isolate == null) {
        throw _Report(
          'The app has no $_probe extension: it did not call '
          'SemanticsAgent.install(), it is a release build, or it was hot '
          'restarted without calling it again. Fix that, then connect again.',
        );
      }
      final response = await vm
          .callServiceExtension(
            _invoke,
            isolateId: isolate,
            args: {'tool': tool, 'input': jsonEncode(request.arguments ?? {})},
          )
          .timeout(callTimeout);
      final text = response.json?['text'];
      if (text is! String) {
        throw _Report(
          'The app answered with something unexpected: ${response.json}',
        );
      }
      return _text(text);
    } on _Report catch (r) {
      return _text(r.message, error: true);
    } on TimeoutException {
      return _text(
        'The app stopped responding (no answer in ${callTimeout.inSeconds} s). '
        'It may be paused in the debugger or hung; connect again once it responds.',
        error: true,
      );
    } on RPCError catch (e) {
      return _text('The app rejected the call: ${e.message}', error: true);
    } catch (e) {
      // A closed socket, a dead isolate, a sentinel.
      await _drop();
      return _text(_stopped('$e'), error: true);
    }
  }
}
