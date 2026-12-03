# semantics_agent: spec

Last updated: 2026-12-01. Owner approved starting the package on 2026-12-01 ("لا، نبدأ الحزمة"). A product only if it works well. Working name, not checked for publication (`agent_bridge` is taken on pub.dev).

Evidence: [benchmark results](benchmark/RESULTS.md). A generic layer derived from the semantics tree, with batched actions, drove a test screen in 8 calls / $0.052 against 36 calls / $0.140 for the best existing tool, with no change to the app. The prototype is `benchmark/bench_app/lib/semantics_bridge/`.

Goal: an agent drives a running Flutter app (debug or profile) by reading a compact snapshot built from the semantics tree and running batched steps through semantics actions, with no changes to the app beyond one install line.

## P1 App package `packages/semantics_agent`

- P1.1 Flutter package, depends on Flutter only.
- P1.2 One install call, e.g. `SemanticsAgent.install(allow: ...)`, made in `main()`. It does nothing in release builds (`kReleaseMode`) and registers two VM-service extensions, `ext.semantics_agent.snapshot` and `ext.semantics_agent.invoke`.
- P1.3 Behaviour ported from the prototype, generic and with no knowledge of any app:
  - snapshot: roles from flags, label, value, state (enabled, selected, toggled, checked, focused), section, row text and actions;
  - query: by text, section and kind;
  - act: a step list (ref, path `Section > Label`, or label; action; args), re-resolved each step, waiting for frames with a 3 s give-up, stopping at the first failure and returning the diff and values.
- P1.4 `allow` callback per step, which can refuse. Refusals return "The app refused".
- P1.5 Every render view, not only the first. Multiple views are listed by view.
- P1.6 Tests against fixture screens inside the package's own `test/`, covering: text field; dropdown; switch with a duplicate label in two sections; lazy list with row menus; dialog; tabs; refusal by `allow`; and a frame stall that gives up rather than hangs. Plus the prototype's no-app-knowledge scan, adapted.

## P2 MCP server `packages/semantics_agent_mcp`

- P2.1 Dart command-line program speaking MCP over stdio. It may depend on `dart_mcp` and `vm_service` (pinned exact versions). It must not depend on the app package.
- P2.2 Tools:
  - `connect`: a VM service URI (ws:// or http://, as printed by `flutter run`). It finds the isolate that has the extensions.
  - `snapshot`, `query`, `act`: same names, descriptions and input schemas as the study's semantics arm (`benchmark/bench/semantics-tools.json`), with benchmark-specific wording removed.
  - `disconnect`.
- P2.3 A clear error when not connected, when the extensions are missing (the app did not call install, or is a release build), or when the app stops responding.
- P2.4 A test that runs the server against a real `flutter test`-free target: a tiny example app under `example/` launched with `flutter run -d macos`, driven through MCP stdio from a test or script.

## P3 Documentation

- P3.1 README: install line, how to register the MCP server with Claude Code, what it cannot do (taken from RESULTS.md: closed dropdown options, unbuilt tabs or rows, needs-a-person marks, agent-source tagging), and debug/profile only.
- P3.2 CHANGELOG.

## P4 First real-app trial (next increment)

The owner chose a production B2B app (private, not named) on 2026-12-01. It has no macOS target: the trial runs on an iOS simulator or Android emulator, and it needs a signed-in account with its backend running locally. The install line goes behind `!kReleaseMode` on a branch only, never merged without the owner's yes. The app's own repository rules apply inside that repo.

## P5 Fixes from the first trial (owner approved 2026-12-01, "أيوه، صلّحها")

See [docs/2026-12-01-real-app-trial.md](docs/2026-12-01-real-app-trial.md).

- P5.1 `setValue` on an obscured field succeeds when the text took. The read-back is masked, so it is checked by length, or not checked at all when the length is unreadable.
- P5.2 Any node that carries a selected state reports `selected` (true or false), not only tabs. Nodes that have no selected state carry no field.
- P5.3 The text of an obscured field never leaves the app: not in `changed`, `diff`, `values`, error messages or the allow request. Its value shows as hidden.
- P5.4 The tool descriptions document `nNN` refs from a snapshot as `ref` values, and `scrollUp`/`scrollDown` on a list.

## P6 Claude Code plugin and marketplace (owner approved 2026-12-02, "أيوه، اعملها")

The repository (github.com/loqmanali/semantics_agent) is both a marketplace and one plugin, so it installs with `claude plugin marketplace add loqmanali/semantics_agent`, then `claude plugin install semantics-agent@<marketplace>`.

- P6.1 `.claude-plugin/marketplace.json` and `.claude-plugin/plugin.json` at the repository root. The plugin source is `"./"` (the repository is small). The MCP server is declared inline in `plugin.json`, not in a root `.mcp.json`, so working inside this repository does not register it twice.
- P6.2 A launch script runs the server from source. It finds `dart` (PATH, then `FLUTTER_ROOT`, then a `flutter` on PATH), and runs `dart pub get` only when needed. stdout carries only MCP traffic and all its own messages go to stderr. If no Dart is found, it exits with a clear message.
- P6.3 A skill teaches an agent when and how to use the tool:
  - when: checking a running Flutter app's behaviour in a debug or profile build;
  - setup: the install line, and starting the app with `flutter run` in the background to read the VM service address;
  - use: connect, snapshot, batched act, query;
  - limits and safety: the README limits; refs last one app run; never echo secrets; `allow`.
- P6.4 The tool text says refs last only within one app run (finding 2 of the second trial).
- P6.5 `claude plugin validate --strict` passes. The README gains an install section. Versions are bumped to 0.1.2.

## P7 Auto-connect (owner approved 2026-12-03, "Auto-connect")

The agent no longer needs the address `flutter run` prints.

- P7.1 `connect` takes `uri` as optional. With `uri`, it behaves exactly as before.
- P7.2 Without `uri`, the server finds the running apps itself through the Dart Tooling Daemons on this machine (`dart tooling-daemon --list --machine`, then each daemon's connected VM services). Each probe has a short timeout; a daemon or app that does not answer is skipped quietly.
- P7.3 Only apps that registered the package's extension count. Exactly one: connect to it and say which app (workspace root, address). Several: connect to none and list them, so the agent picks one by `uri`; it never guesses, because `act` presses real buttons. None: a clear error saying to start the app with `flutter run` and call `SemanticsAgent.install()`, or pass `uri`.
- P7.4 Every text that says "call connect with the address" is updated: the tool description, the server instructions, the skill, the README, the changelogs. Versions are bumped to 0.1.3.
- P7.5 Verified with no address against one running app (e2e), and against two running apps (refuse and list).

## P8 No frame stall in a hidden window (owner approved 2026-12-03, "Fix frame stall first")

The no-package spike found that when the app's window is hidden (lifecycle `hidden`, as when it is launched from a background shell), the framework does not schedule frames, so every wait for a frame times out: about 3 s per snapshot and about 9 s per one-step act.

- P8.1 The wait for a frame asks for a forced frame when frames are disabled, so it gets a frame instead of timing out. A visible app behaves as before.
- P8.2 A test fails on the old code and passes on the new: with frames disabled, a snapshot and a press finish without the stall.
- P8.3 Measured on the example app launched hidden: snapshot and act times before and after.

## P9 Open-source release (owner approved 2026-12-04: MIT, fresh history, harness included, private trial anonymised)

- P9.1 An MIT `LICENSE` at the root; each publishable package carries a copy (pub reads the file; pubspec has no license field), and the plugin manifest says MIT.
- P9.2 Nothing about the owner's other projects is published: no app names, client names, local folders or absolute paths, in files or in history. The private-app trial appears only anonymised ("a production B2B app"). The owner's public GitHub handle may stay where it is the repository's address or the author.
- P9.3 The benchmark harness is in the repository (`benchmark/`): the test app, the four arms' runner, the tool definitions and the results table, with relative paths and how to rerun it. Raw run logs, prompts that carry the owner's local setup, and build output are not included. The README says the semantics arm was measured with the prototype this package was ported from.
- P9.4 A designed README: what it is, why (the numbers, with caveats), install, use, limits, safety, license. Its images (banner, benchmark chart) read in GitHub's light and dark themes. The design study lives in `design/` and is not part of the public release.
- P9.5 The public repository starts from one clean commit; the private history stays private. Making anything public waits for the owner's explicit go.

## P10 pub.dev (owner approved 2026-12-04, "ممكن تجهز الباكج على pub.dev")

Both names were free on 2026-12-04 (`semantics_agent`, `semantics_agent_mcp`: pub.dev API 404).

- P10.1 Both packages are publishable: no `publish_to: none`; description (60–180 characters), `homepage`/`repository`/`issue_tracker`, `topics`; dependency constraints pub accepts; a package README, CHANGELOG and LICENSE in each; an `example/` that pub shows for the Flutter package.
- P10.2 `semantics_agent_mcp` installs as a command with `dart pub global activate semantics_agent_mcp` (an `executables` entry). The root README gives that as the manual install; the Claude Code plugin keeps running from its clone.
- P10.3 `dart pub publish --dry-run` (and `flutter pub publish --dry-run` for the Flutter package) report no warnings, and the tests still pass. pana is run if available and its score reported.
- P10.4 Publishing itself is the owner's step: it needs their Google sign-in and cannot be undone. The order is `semantics_agent` first, then `semantics_agent_mcp`.

## P11 Continuous integration (owner approved 2026-12-04, "ابدأ بإعادة القياس والفحص الآلي")

- P11.1 A GitHub Actions workflow runs on every push to main and every pull request: analyze and test both packages (`flutter analyze`, `flutter test` for `semantics_agent`; `dart analyze`, `dart test -x slow` for `semantics_agent_mcp`), the benchmark app's analyze and tests, and `pub publish --dry-run` for both packages.
- P11.2 Flutter is pinned to the version the packages require; the slow macOS e2e is not in CI (it launches an app), and the workflow says so.
- P11.3 The first run on GitHub is green, and the README shows its status badge.

## P12 Benchmark on the published package (owner approved 2026-12-04, same message; about $2 of model use)

- P12.1 A fifth arm, `package`, drives the benchmark screen with the published `semantics_agent` 0.1.4 (one install line in the app) and the published `semantics_agent_mcp` tools, through the same one-command-tool harness, task and prompt as the other arms.
- P12.2 It runs 3 times, and `tapir` (the best existing tool) is rerun 3 times on the same day, so the headline comparison is same-day. The other arms' old numbers stay in the table, marked with their date.
- P12.3 RESULTS.md, the benchmark README, the root README (table, card SVGs, caption) and the CHANGELOG show the new numbers, whatever they are, with n, date and model. The caveat "measured on its prototype" goes away only for numbers that really came from the package.
- P12.4 Raw logs stay out of the repository, as before.

## Not in this increment

Optional hand declarations (confirm marks, agent-source tagging, typed values, closed options).
