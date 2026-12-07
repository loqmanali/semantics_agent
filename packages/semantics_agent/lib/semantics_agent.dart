// spec: P1.2 the one public entry point.
import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'src/bridge.dart';

export 'src/bridge.dart' show AgentAction, Allow;

/// Lets an agent drive this app through the VM service. Debug and profile
/// builds only.
abstract final class SemanticsAgent {
  static SemanticsBridge? _bridge;

  /// Call once in `main()`. Does nothing in a release build. Turns semantics on
  /// and registers `ext.semantics_agent.snapshot` and
  /// `ext.semantics_agent.invoke`. [allow] is asked before every step and may
  /// refuse it.
  static void install({Allow? allow}) {
    if (kReleaseMode || _bridge != null) return;
    WidgetsFlutterBinding.ensureInitialized();
    final bridge = _bridge = SemanticsBridge(allow: allow)..start();
    // spec: P14.1 snapshot and query are lines of text, passed as they are;
    // act and errors are JSON.
    developer.ServiceExtensionResponse reply(Object? out) =>
        developer.ServiceExtensionResponse.result(
          jsonEncode({'text': out is String ? out : jsonEncode(out)}),
        );
    developer.registerExtension(
      'ext.semantics_agent.snapshot',
      (method, params) async => reply(await bridge.snapshot()),
    );
    developer.registerExtension('ext.semantics_agent.invoke', (
      method,
      params,
    ) async {
      try {
        final input =
            jsonDecode(params['input'] ?? '{}') as Map<String, Object?>;
        return reply(switch (params['tool']) {
          'act' => await bridge.act(input),
          'query' => await bridge.query(input),
          'snapshot' => await bridge.snapshot(),
          final t => {'error': 'No tool "$t". Tools: act, query, snapshot.'},
        });
      } catch (e) {
        return reply({'error': '$e'});
      }
    });
  }
}
