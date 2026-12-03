# semantics_agent

Let an AI agent drive a running Flutter app through its accessibility (semantics) tree. One line in the app, no other change.

The agent reads a short list of what is on screen, then sends one batched `act` call with every step it can plan (set a field, flip a switch, press a button, pick a menu item, scroll to find a row). This package is the app side; the agent side is the MCP server [`semantics_agent_mcp`](https://pub.dev/packages/semantics_agent_mcp).

## Install

```sh
flutter pub add semantics_agent
```

```dart
import 'package:semantics_agent/semantics_agent.dart';

void main() {
  SemanticsAgent.install(); // debug and profile only
  runApp(const MyApp());
}
```

## Safety

- Release builds do nothing: `install` returns at once when `kReleaseMode` is true.
- Veto any step with `SemanticsAgent.install(allow: (action) => ...)`. Return `false` and the step fails with "The app refused".
- Obscured fields come back as `(hidden, N characters)`.
- Do not point an agent at an app connected to a production backend.

## More

Benchmark, how it works, the MCP tools and what it cannot do: the [project README](https://github.com/loqmanali/semantics_agent#readme).
