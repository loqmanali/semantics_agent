# Changelog

## Unreleased

Skill renamed (plugin 0.1.5).

- The plugin's skill is now `drive-flutter-app` (folder `skills/drive-flutter-app/`), so Claude Code lists it as `semantics-agent:drive-flutter-app` instead of `semantics-agent:semantics-agent`. Plugin version 0.1.5; package versions unchanged.

Benchmark on the published package (spec P12).

- New `package` arm in `benchmark/`: the published `semantics_agent` 0.1.4 and `semantics_agent_mcp` 0.1.4, same task and prompt. Median of 3 on 2026-12-04, same day as a tapir rerun: 119.8k tokens against 477.5k (4.0x fewer), $0.049 against $0.130 (2.7x cheaper), 11 calls against 32, all correct. The 2026-12-01 prototype numbers stay in `benchmark/RESULTS.md`, marked with their date. No package code change.

pub.dev ready (spec P10).

- Both packages are publishable: pubspec metadata, package READMEs, `example/` for `semantics_agent`, and an `executables` entry so `dart pub global activate semantics_agent_mcp` installs the `semantics_agent_mcp` command. No code change; versions stay at 0.1.4.

## 0.1.4

No frame stall in a hidden window (spec P8).

- The wait for a frame asks for a forced frame when the framework has frames disabled (lifecycle `hidden`, as when the app is launched from a background shell), so a snapshot no longer takes about 3 s and a one-step act about 9 s. A visible app behaves as before.
- Both packages at 0.1.4.

## 0.1.3

Auto-connect (spec P7).

- `connect` takes `uri` as optional. Without it, the server asks the Dart tooling daemons (`dart tooling-daemon --list --machine`) for running apps and keeps those that called `SemanticsAgent.install()`. One app: it connects and names it. Several: it connects to none and lists them. None: a clear error. With `uri` it works as before.
- No new dependency: the daemon is asked over a plain websocket.
- Tool description, server instructions, skill and README updated. Both packages at 0.1.3.

## 0.1.2

Claude Code plugin and marketplace (spec P6).

- Root `.claude-plugin/plugin.json` and `marketplace.json` (marketplace `loqman-flutter`, plugin `semantics-agent`); the MCP server is declared inline in `plugin.json`.
- `scripts/semantics-agent-mcp.sh` starts the server from source: finds Dart, runs `dart pub get` only when needed, keeps stdout for MCP only.
- Skill `skills/semantics-agent/SKILL.md`.
- Tool text says refs last only within one app run. README install section. Both packages at 0.1.2.

## 0.1.0

First version, ported from the study's prototype (kept in `benchmark/`).

- `semantics_agent`: `SemanticsAgent.install({allow})`; extensions `ext.semantics_agent.snapshot` and `ext.semantics_agent.invoke`; no-op in release builds. Snapshot, query and batched act (3 s frame give-up, stop at first failure, diff and values). `allow` per step. Every render view is read (the prototype read the first only); with several views each component carries `view`.
- `semantics_agent_mcp`: MCP over stdio with `connect`, `snapshot`, `query`, `act`, `disconnect` (`dart_mcp` 0.5.2, `vm_service` 15.4.0, both pinned). Tool descriptions and schemas are the study's, with edits: `query`'s example kind is `combobox` (the reader has no `select`), `snapshot` mentions `view`, and two phrases tied to a form's save were trimmed from `act`.
- Tests: fixture screens in the package, server tests without an app, and an end-to-end script against `example/` on macOS.
