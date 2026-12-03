// spec: P1.2 install registers once and is safe to call again. (The release
// no-op is `kReleaseMode`, which a test run cannot switch on.)
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:semantics_agent/semantics_agent.dart';

void main() {
  test('install turns semantics on and can be called twice', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    expect(SemanticsBinding.instance.semanticsEnabled, false);
    SemanticsAgent.install(allow: (a) => true);
    expect(SemanticsBinding.instance.semanticsEnabled, true);
    SemanticsAgent.install(); // a second registration would throw
  });
}
