# semantics_agent_example

A tiny macOS app (text field, switch, button) that calls `SemanticsAgent.install()`. Driven by `packages/semantics_agent_mcp/tool/e2e.sh`. App Sandbox is off in `DebugProfile.entitlements` (the VM service needs `network.server`).
