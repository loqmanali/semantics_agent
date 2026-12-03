#!/bin/sh
# spec: P6.2 starts the MCP server from source. stdout is the MCP channel:
# nothing here may write to it, so every message and `dart pub get` go to stderr.
# no external commands before dart is found: PATH may be empty
root=$(cd "${0%/*}/.." && pwd)

if command -v dart >/dev/null 2>&1; then
  dart=$(command -v dart)
elif [ -n "${FLUTTER_ROOT:-}" ] && [ -x "$FLUTTER_ROOT/bin/dart" ]; then
  dart="$FLUTTER_ROOT/bin/dart"
elif fl=$(command -v flutter 2>/dev/null) && [ -x "${fl%/*}/dart" ]; then
  dart="${fl%/*}/dart"
else
  echo "semantics-agent: Dart not found. Put dart on the PATH Claude Code starts with, or set FLUTTER_ROOT to your Flutter SDK folder." >&2
  exit 1
fi

cd "$root/packages/semantics_agent_mcp" || exit 1
pc=.dart_tool/package_config.json
if [ ! -f "$pc" ] || [ pubspec.yaml -nt "$pc" ] || [ pubspec.lock -nt "$pc" ]; then
  "$dart" pub get >&2 || { echo "semantics-agent: dart pub get failed." >&2; exit 1; }
fi
exec "$dart" run bin/semantics_agent_mcp.dart
