// spec: B3.5 the same extension pair as the declared bridge (ext.bench.snapshot /
// ext.bench.invoke), registered only for the semantics arm, debug/profile only.
import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

import 'bridge.dart';

void registerSemanticsBridge(SemanticsBridge bridge) {
  if (kReleaseMode) return;
  bridge.start();
  developer.ServiceExtensionResponse reply(Object? out) =>
      developer.ServiceExtensionResponse.result(
        jsonEncode({'text': jsonEncode(out)}),
      );
  developer.registerExtension(
    'ext.bench.snapshot',
    (method, params) async => reply(await bridge.snapshot()),
  );
  developer.registerExtension('ext.bench.invoke', (method, params) async {
    try {
      final input = jsonDecode(params['input'] ?? '{}') as Map<String, Object?>;
      return reply(switch (params['tool']) {
        'act' => await bridge.act(input),
        'query' => await bridge.query(input),
        'snapshot' => {'components': await bridge.snapshot()},
        final t => {'error': 'No tool "$t". Tools: act, query, snapshot.'},
      });
    } catch (e) {
      return reply({'error': '$e'});
    }
  });
}
