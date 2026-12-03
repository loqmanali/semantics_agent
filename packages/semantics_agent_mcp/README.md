# semantics_agent_mcp

An [MCP](https://modelcontextprotocol.io) server (stdio) that lets an AI agent drive a running Flutter app through its semantics tree. The app must call `SemanticsAgent.install()` from the [`semantics_agent`](https://pub.dev/packages/semantics_agent) package, in a debug or profile build.

## Install

```sh
dart pub global activate semantics_agent_mcp
claude mcp add semantics-agent -- semantics_agent_mcp
```

Add `-s user` to register it for every project. The `semantics_agent_mcp` command must be on the `PATH` that Claude Code starts with (`~/.pub-cache/bin`). Any MCP client works the same way: run `semantics_agent_mcp` as a stdio server.

## Tools

| Tool | What it does |
|---|---|
| `connect` | Connects to a running app that called `install()`. With no address it finds the app by asking the Dart tooling daemons; one app connects, several are listed and none is picked. Or pass the VM service address `flutter run` prints. |
| `snapshot` | Lists the components on screen: ref, kind, label, value or state, actions. |
| `query` | Finds components by text. |
| `act` | Runs a batch of steps in order and stops at the first failure: `setValue`, `setChecked`, `press`, `scrollUp`, `scrollDown`, `expect`. |
| `disconnect` | Closes the connection. The app keeps running. |

## More

Benchmark, safety and limits: the [project README](https://github.com/loqmanali/semantics_agent#readme).
