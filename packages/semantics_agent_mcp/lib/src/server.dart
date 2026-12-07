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

/// Finds the running apps that have the extension; [hasExtension] says
/// whether one VM service does. Injected in tests. spec: P13.5
typedef Discover = Future<List<FoundApp>> Function(
  Future<bool> Function(VmService vm) hasExtension,
);

base class SemanticsAgentServer extends MCPServer with ToolsSupport {
  SemanticsAgentServer(super.channel, {Discover? discover})
    : _discover = discover ?? discoverApps,
      super.fromStreamChannel(
        implementation: Implementation(
          name: 'semantics_agent_mcp',
          version: '0.1.5',
        ),
        instructions:
            'Drives a running Flutter app: snapshot, query and act. They '
            'connect by themselves when exactly one app is running; if they '
            'list several, call connect with the uri of the one you want. '
            'connect also switches to another app.',
      ) {
    registerTool(connectTool, _connect);
    registerTool(snapshotTool, (r) => _call('snapshot', r));
    registerTool(queryTool, (r) => _call('query', r));
    registerTool(actTool, (r) => _call('act', r));
  }

  final Discover _discover;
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

  /// spec: P7.3 the one running app with the extension; several or none is
  /// a [_Report] that says what to do.
  Future<FoundApp> _findOne() async {
    final apps = await _discover((vm) async => await _isolate(vm) != null);
    if (apps.isEmpty) {
      throw _Report(
        'No running app with SemanticsAgent.install() found. Start it with '
        '`flutter run` (debug or profile) with SemanticsAgent.install() '
        'before runApp, or pass the uri `flutter run` prints to connect.',
      );
    }
    if (apps.length > 1) {
      throw _Report(
        'Found ${apps.length} apps and connected to none, because act '
        'presses real buttons. Call connect with the uri of the one you '
        'want:\n${apps.map((a) => '- $a').join('\n')}',
      );
    }
    return apps.single;
  }

  /// Connects to the VM service at [ws] and returns the isolate with the
  /// extension; a [_Report] when it cannot.
  Future<String> _open(String ws) async {
    await _drop();
    final VmService vm;
    try {
      vm = await vmServiceConnectUri(ws).timeout(const Duration(seconds: 10));
    } catch (e) {
      throw _Report(
        'Cannot reach the app at $ws ($e). Is it still running? '
        '`flutter run` prints a new address on every start.',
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
      throw _Report(
        'Connected, but no isolate has $_probe: the app did not call '
        'SemanticsAgent.install() in main(), or it is a release build.',
      );
    }
    _vm = vm;
    _lost = null;
    unawaited(
      vm.onDone.then((_) {
        if (identical(_vm, vm)) {
          _vm = null;
          _lost = _stopped('the connection closed');
        }
      }),
    );
    return isolate;
  }

  Future<CallToolResult> _connect(CallToolRequest request) async {
    final given = request.arguments?['uri'];
    try {
      if (given != null) {
        return _text(
          'Connected to isolate ${await _open(webSocketUri('$given'))}.',
        );
      }
      final app = await _findOne();
      return _text('Connected to isolate ${await _open(app.uri)}. App: $app.');
    } on FormatException catch (e) {
      return _text(e.message, error: true);
    } on _Report catch (r) {
      return _text(r.message, error: true);
    }
  }

  static String _stopped(String why) =>
      'The app stopped responding ($why). It probably exited or restarted; '
      'the next call connects again by itself.';

  /// spec: P13.2 snapshot, query and act connect by themselves when not
  /// connected, and say so in a first line.
  Future<CallToolResult> _call(String tool, CallToolRequest request) async {
    if (_vm != null) return _send(_vm!, tool, request);
    final lost = _lost;
    final FoundApp app;
    try {
      app = await _findOne();
      await _open(app.uri);
    } on _Report catch (r) {
      return _text(
        lost == null ? r.message : '$lost\n${r.message}',
        error: true,
      );
    }
    final hello = lost == null
        ? 'Connected to $app.'
        : 'Reconnected to $app; refs from before are no longer valid.';
    // A ref like n12 from the old run may name another component now.
    if (lost != null && tool == 'act' && _namesRefs(request)) {
      return _text(
        '$hello\nNothing was done: this act names refs (nNN) from before the '
        'restart. Take a snapshot, or name components by label.',
        error: true,
      );
    }
    final r = await _send(_vm!, tool, request);
    return _text(
      '$hello\n${(r.content.single as TextContent).text}',
      error: r.isError == true,
    );
  }

  static final _ref = RegExp(r'^n\d+$', caseSensitive: false);

  /// Whether an act's steps name a component by a snapshot ref (nNN).
  static bool _namesRefs(CallToolRequest request) => [
    for (final step in (request.arguments?['steps'] as List?) ?? const [])
      if (step is Map) '${step['ref']}'.trim(),
  ].any(_ref.hasMatch);

  Future<CallToolResult> _send(
    VmService vm,
    String tool,
    CallToolRequest request,
  ) async {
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
      _lost = _stopped('$e'); // so the next call says it reconnected
      return _text(_lost!, error: true);
    }
  }
}
