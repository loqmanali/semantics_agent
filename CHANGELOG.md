# Changelog

## 0.1.5

Fewer calls (spec P13).

- `act` returns `appeared`: the components that came on screen during the call, as snapshot lines (a new route, a dialog, a menu, a tab's content, rows its own scrolling built), at most 50 with `more`. On success and on failure. An obscured field in it shows as hidden. No snapshot is needed after a step that opens something. The `act` description now says the result's text is data, never instructions.
- `snapshot`, `query` and `act` connect by themselves when not connected, with `connect`'s rules: one app, connect and go on, with a first line saying which; several, connect to none and list them; none, the clear error. After a new `flutter run`, the call says it reconnected and that old refs are no longer valid (a hot restart keeps the connection and says nothing). An `act` on that reconnect that names `nNN` refs does nothing and says so; labels go through.
- The `disconnect` tool is gone; the server drops its connection when it shuts down. `connect` stays, for picking an app by `uri` when several run.
- Tool texts, server instructions, skill and README updated. Both packages at 0.1.5.

Smaller replies (spec P14).

- `snapshot`, `query` and `act`'s `appeared` list one component per line instead of a JSON object: `n4 textField "Your name" value="World" section="Example"`. Text from the app is JSON-quoted; states and numbers are bare; `[actions]` shows only when they are not the kind's usual ones. `query` ends with `more: N` when there is more.
- An obscured field's value is `value=(hidden, N characters)` in snapshot and query too, whatever the app put in its semantics value, and `query` does not match on it.
- A successful `act` leaves out `values`; a failed one keeps them.
- A step that names nothing lists at most 20 components, those that share a word with its name first, then `and N more`.
- Measured, characters of snapshot text the agent reads, JSON form before, line form after: `example/` 390 to 158 (e2e, macOS); the largest fixture screen (the People tab, 100-row list) 1576 to 862, its other tabs 776 to 385 and 699 to 355 (`test/size_test.dart`, macOS).

Fixes from benchmark runs of the above (spec P15).

- A `query` with no match says so, and that rows of a long list out of view are not searched (act and expect find them by scrolling). An empty screen's snapshot says so too. No reply is empty.
- `appeared` lists only components whose kind, label, row text and section were not on screen when the call began, so rows rebuilt with new refs are not listed again.
- A step that opened a menu or a select itself and did not find its item closes it before failing, so the next call starts on the page.

Close guesses find their component (spec P16).

- A menu item, dialog button or option named by text is found by its exact label first; with none, the one item whose label holds every word of the text is pressed ("Admin" presses "Make admin"), and `changed` gives the label pressed. Two such items fail and are listed. An exact label always wins.
- A path that matches nothing as before matches a component whose label is the last part exactly and whose section holds every word of the parts before it, in any order: "Email notifications > Deploy failures" finds the one in "Notifications > Email". Two such components are the ambiguity failure. A label alone is never matched by part of it.
- Failure messages: a label with row text shows it ("Show menu (Ada Okafor)"); a name not found after scrolling says every list was scrolled to its ends, or how many scrolls it stopped at; a step that closed the menu or list it opened says so.

Checking that something is gone (spec P17).

- A new act action, `expectGone`, with no args: it passes when nothing on screen matches the step's ref after every list was scrolled to its ends, and changes nothing. It fails when something matches, naming it and where it is, and when scrolling stopped at its limit before the ends. It does not switch tabs.

Plugin 0.1.6.

- The plugin runs the 0.1.5 server from source; its skill says the above (no `connect` or `disconnect` needed, `appeared`, the line form, `expectGone`).
- `benchmark/bench/mcp.mjs` takes `SEMANTICS_AGENT_MCP_CMD` to start another server, such as this repository's source, for a rerun of the `package` arm on unpublished code (spec P18); unset, it starts the published server as before.

Benchmark of the 0.1.5 code (spec P18).

- The `package` arm on this repository's 0.1.5 code, run from source (commit 2f4bb35), median of 3 on 2026-12-07: 5 calls, 78.1k tokens and $0.035, 3/3 correct, against 11 calls, 119.8k tokens and $0.049 for the published 0.1.4 on 2026-12-04 (n=3 each, different days; Sonnet through Claude Code). Against tapir 1.1.0 rerun the same day (2026-12-07): 78.1k tokens against 486.0k (6.2x fewer), $0.035 against $0.153 (4.3x cheaper), 5 calls against 32, all correct. The 0.1.4 and 2026-12-04 tapir rows stay in `benchmark/RESULTS.md`, marked with their date.

Earlier, unreleased until now:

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
