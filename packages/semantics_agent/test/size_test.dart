// spec: P14.5 the size, in characters, of the snapshot text the agent reads,
// for each screen of the largest fixture. Printed, for the CHANGELOG.
import 'package:flutter/foundation.dart';

import 'harness.dart';

void main() {
  testPlatform = TargetPlatform.macOS;
  for (final tab in ['General', 'People', 'Alerts']) {
    bridgeTest('snapshot size: $tab', (t) async {
      final (b, _) = await open(t);
      await b.act({
        'steps': [step(tab, 'press')],
      });
      final text = await b.snapshot();
      // ignore: avoid_print
      print('[size] $tab: ${text.length} characters');
    });
  }
}
