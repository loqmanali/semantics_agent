# Benchmark: how an agent drives a Flutter app

Four ways of letting a Claude Code agent operate the same Flutter screen, measured on the same task. Results and caveats: [RESULTS.md](RESULTS.md).

## What is measured

One settings screen of a macOS debug app, one task:

> rename the project to Atlas, set the visibility to Internal, make Priya Shah an admin, remove Tom Becker (confirm when asked), turn on Deploy failures and turn off Weekly digest in Email notifications, leave Slack as it is, save.

Per run: tool calls, characters the tool returned, seconds, tokens, cost, and whether the saved settings are correct (checked from the app's own save log by `bench_app/tool/check_log.dart`). Model: Claude Sonnet through the `claude` CLI, one command tool (`node bench/tool.mjs <arm> <tool> ...`), empty working folder, same system prompt and task text for every arm.

## The four arms

| Arm | What it is | Where it comes from |
|---|---|---|
| `marionette` | Widget tree, taps, screenshots | [`marionette_flutter`](https://pub.dev/packages/marionette_flutter) 0.7.0 and its CLI, third party |
| `tapir` | Semantics tree, one tap per call | [`tapir`](https://pub.dev/packages/tapir) 1.1.0, third party |
| `bridge` | Upper bound, not a tool: hand-written declarations of the screen's state and actions, batched `act` | `bench_app/lib/bridge/`, written for this screen |
| `semantics` | Generic layer derived from the semantics tree, batched `act`, no declarations | `bench_app/lib/semantics_bridge/` |

The `semantics` arm is the **prototype this package was ported from**, not the published `semantics_agent`. The package differs from it (every render view is read, redaction of obscured fields, selected state on buttons, `allow` per step, fixes from real-app trials; see the CHANGELOG), so these numbers describe the prototype. They are medians of 3 runs per arm, on one screen, with one model.

## Third-party tools

Nothing from marionette or tapir is vendored. Both are fetched from pub.dev at pinned versions:

- The app depends on `marionette_flutter` and `tapir` (`bench_app/pubspec.yaml`); `flutter pub get` downloads them. The `tapir` arm runs its CLI as `dart run tapir ...` from `bench_app/`.
- The marionette CLI is a separate package. `bench/marionette_cli_pkg/` only pins `marionette_cli` 0.7.0 and holds a short entry point; you compile it once (below).

## Rerun it

Prerequisites: macOS, Flutter on `PATH`, Node 22 or newer (global `WebSocket`, `import.meta.dirname`), the `claude` CLI logged in. Set `CLAUDE_BIN` if it is not on `PATH` as `claude`.

```sh
# 1. The test app's checks
cd benchmark/bench_app && flutter pub get && flutter analyze && flutter test

# 2. The marionette command line tool (once)
cd ../bench/marionette_cli_pkg && dart pub get && dart compile exe bin/marionette.dart -o ../marionette-cli

# 3. One debug build per arm, into bench/apps/<arm>/
cd .. && for a in marionette tapir bridge semantics; do ./build.sh $a; done

# 4. A run: node run.mjs <arm> <n>. Each one calls `claude` and costs money.
MAX_CLAUDE_RUNS=15 node run.mjs semantics 1

# 5. The table, from bench/runs/<arm>/<n>/result.json
node results.mjs
```

`MAX_CLAUDE_RUNS` (default 3) caps how many `claude` invocations the harness makes in total, counted in `bench/runs/claude-runs.txt`. The study's 15 runs (three per arm in the table, plus pilots) cost about $1.93 in total. Raw logs, prompts and prebuilt apps are not in the repository; reruns write them under `bench/runs/` and `bench/apps/`, which are git-ignored.

`bench/hand.mjs <arm>` starts one arm's app for trying `tool.mjs` by hand. `bench/make-semantics-tools.mjs` shows how `semantics-tools.json` was derived from `bridge-tools.json`.

## Notes

- The `// spec: B..` comments refer to the study's own spec, which is not published; they are kept as written.
- `bench/save/*.jsonl` (what each arm's app saved) is not included; it is a run output.
