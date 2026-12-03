# Example

Install the server, register it with Claude Code, then start a Flutter app that calls `SemanticsAgent.install()` (see the `semantics_agent` package) with `flutter run`:

```sh
dart pub global activate semantics_agent_mcp
claude mcp add semantics-agent -- semantics_agent_mcp
```

Then ask the agent to check the app. It calls `connect` (no address needed), `snapshot`, and `act`.
