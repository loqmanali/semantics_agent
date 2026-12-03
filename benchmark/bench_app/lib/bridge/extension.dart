// spec: B3.3 one registerExtension pair, debug/profile only.
import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

import 'registry.dart';

/// `ext.bench.snapshot` and `ext.bench.invoke {tool, input}` (tool: act|query).
void registerBridge(Bridge bridge) {
  if (kReleaseMode) return;
  developer.registerExtension(
    'ext.bench.snapshot',
    (method, params) async => developer.ServiceExtensionResponse.result(
      jsonEncode({'text': jsonEncode(bridge.snapshot())}),
    ),
  );
  developer.registerExtension('ext.bench.invoke', (method, params) async {
    try {
      final input = jsonDecode(params['input'] ?? '{}') as Map<String, Object?>;
      final out = switch (params['tool']) {
        'act' => await bridge.act(input),
        'query' => bridge.query(input),
        'snapshot' => {'components': bridge.snapshot()},
        final t => {'error': 'No tool "$t". Tools: act, query, snapshot.'},
      };
      return developer.ServiceExtensionResponse.result(
        jsonEncode({'text': jsonEncode(out)}),
      );
    } catch (e) {
      return developer.ServiceExtensionResponse.result(
        jsonEncode({
          'text': jsonEncode({'error': '$e'}),
        }),
      );
    }
  });
}
