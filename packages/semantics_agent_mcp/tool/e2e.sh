#!/bin/sh
# spec: P2.4 end-to-end: builds and launches ../../example on macOS, drives it
# through the MCP server over stdio, then stops everything. Re-runnable.
# Needs `flutter` on PATH, or FLUTTER=/path/to/flutter.
set -e
cd "$(dirname "$0")/.."
dart pub get >/dev/null
exec dart test -t slow test/e2e_test.dart
