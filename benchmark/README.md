# Benchmark: how an agent drives a Flutter app

Five ways of letting a Claude Code agent operate the same Flutter screen, measured on the same task. Results and caveats: [RESULTS.md](RESULTS.md).

## What is measured

One settings screen of a macOS debug app, one task:

> rename the project to Atlas, set the visibility to Internal, make Priya Shah an admin, remove Tom Becker (confirm when asked), turn on Deploy failures and turn off Weekly digest in Email notifications, leave Slack as it is, save.

Per run: tool calls, characters the tool returned, seconds, tokens, cost, and whether the saved settings are correct (checked from the app's own save log by `bench_app/tool/check_log.dart`). Model: Claude Sonnet through the `claude` CLI, one command tool (`node bench/tool.mjs <arm> <tool> ...`), empty working folder, same system prompt and task text for every arm.

## The five arms

| Arm | What it is | Where it comes from |
|---|---|---|
| `marionette` | Widget tree, taps, screenshots | [`marionette_flutter`](https://pub.dev/packages/marionette_flutter) 0.7.0 and its CLI, third party |
| `tapir` | Semantics tree, one tap per call | [`tapir`](https://pub.dev/packages/tapir) 1.1.0, third party |
| `bridge` | Upper bound, not a tool: hand-written declarations of the screen's state and actions, batched `act` | `bench_app/lib/bridge/`, written for this screen |
| `semantics` | The prototype the package was ported from: generic layer derived from the semantics tree, batched `act`, no declarations | `bench_app/lib/semantics_bridge/` |
| `package` | [`semantics_agent`](https://pub.dev/packages/semantics_agent) (`SemanticsAgent.install()`) driven through [`semantics_agent_mcp`](https://pub.dev/packages/semantics_agent_mcp): the published 0.1.4 on 2026-12-04; the 0.1.5 code from source on 2026-12-07 (`SEMANTICS_AGENT_MCP_CMD` and a `pubspec_overrides.yaml`, below) | pub.dev or this repository; `bench/mcp.mjs` |

The `semantics` arm is the **prototype this package was ported from**, measured on 2026-12-01. The `package` arm is the package itself: the app calls `SemanticsAgent.install()`, and `tool.mjs` starts the `semantics_agent_mcp` server over MCP stdio (the published 0.1.4 on 2026-12-04, `dart pub global activate semantics_agent_mcp 0.1.4`; the 0.1.5 code from source on 2026-12-07), connects it to the app's address and calls the tool the model asked for. The model sees that server's own `tools/list` and reads the package's own text. Results are medians of 3 runs per arm, on one screen, with one model; `package` and `tapir` were run the same day, on 2026-12-04 and again on 2026-12-07.

## Third-party tools

Nothing from marionette or tapir is vendored. Both are fetched from pub.dev at pinned versions:

- The app depends on `marionette_flutter` and `tapir` (`bench_app/pubspec.yaml`); `flutter pub get` downloads them. The `tapir` arm runs its CLI as `dart run tapir ...` from `bench_app/`.
- The marionette CLI is a separate package. `bench/marionette_cli_pkg/` only pins `marionette_cli` 0.7.0 and holds a short entry point; you compile it once (below).

## Rerun it

Prerequisites: macOS, Flutter on `PATH`, Node 22 or newer (global `WebSocket`, `import.meta.dirname`), the `claude` CLI logged in. Set `CLAUDE_BIN` if it is not on `PATH` as `claude`.

The `package` arm needs the server. `dart pub global activate semantics_agent_mcp 0.1.4` reproduces the 2026-12-04 row with the app as committed (its `pubspec.lock` holds `semantics_agent` 0.1.4). `dart pub global activate semantics_agent_mcp 0.1.5` needs the app on 0.1.5 too (the override below); that is the code the 2026-12-07 row ran from source.

To run the `package` arm on this repository's code instead of pub.dev: set `SEMANTICS_AGENT_MCP_CMD` to the server command (split on spaces, so an absolute path without spaces), like `SEMANTICS_AGENT_MCP_CMD="$(cd ../.. && pwd)/scripts/semantics-agent-mcp.sh"` from `bench/`, which starts `packages/semantics_agent_mcp` from source.
Give the app the local package with an uncommitted `bench_app/pubspec_overrides.yaml` (git-ignored) holding `dependency_overrides: {semantics_agent: {path: ../../packages/semantics_agent}}`, then rebuild it with `./build.sh package` (this rewrites `bench_app/pubspec.lock`; restore it afterwards).

```sh
# 1. The test app's checks
cd benchmark/bench_app && flutter pub get && flutter analyze && flutter test

# 2. The marionette command line tool (once)
cd ../bench/marionette_cli_pkg && dart pub get && dart compile exe bin/marionette.dart -o ../marionette-cli

# 3. One debug build per arm, into bench/apps/<arm>/
cd .. && for a in marionette tapir bridge semantics package; do ./build.sh $a; done

# 4. A run: node run.mjs <arm> <n>. Each one calls `claude` and costs money.
MAX_CLAUDE_RUNS=15 node run.mjs package 1

# 5. The table, from bench/runs/<arm>/<n>/result.json
node results.mjs
```

`MAX_CLAUDE_RUNS` (default 3) caps how many `claude` invocations the harness makes in total, counted in `bench/runs/claude-runs.txt`. The first study's 15 runs (three per arm, plus pilots) cost about $1.93 in total; the six 2026-12-04 runs (package and tapir, three each) cost $0.61, and the six 2026-12-07 runs $0.60. Raw logs, prompts and prebuilt apps are not in the repository; reruns write them under `bench/runs/` and `bench/apps/`, which are git-ignored.

`bench/hand.mjs <arm>` starts one arm's app for trying `tool.mjs` by hand. `bench/make-semantics-tools.mjs` shows how `semantics-tools.json` was derived from `bridge-tools.json`.

## Notes

- The `// spec: B..` comments refer to the study's own spec, which is not published; they are kept as written.
- `bench/save/*.jsonl` (what each arm's app saved) is not included; it is a run output.
