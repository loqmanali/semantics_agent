// spec: P2.3 a Dart program with a VM service and no semantics_agent extension,
// for the "extensions missing" error. Run with --enable-vm-service=0.
Future<void> main() => Future<void>.delayed(const Duration(minutes: 5));
