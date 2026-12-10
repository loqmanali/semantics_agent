<h1 align="center">
<picture><source media="(prefers-color-scheme: dark)" srcset=".github/readme/lockup-dark.svg"><img src=".github/readme/lockup-light.svg" alt="semantics_agent" width="440"></picture>
</h1>

<p align="center"><strong>Let an AI agent drive a running Flutter app through its accessibility tree.</strong><br> One line in the app, no other change.</p>

<p align="center">
<a href="https://pub.dev/packages/semantics_agent"><img src="https://img.shields.io/pub/v/semantics_agent" alt="pub version"></a>
<a href="https://pub.dev/packages/semantics_agent/score"><img src="https://img.shields.io/pub/points/semantics_agent" alt="pub points"></a>
<a href="https://github.com/loqmanali/semantics_agent/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/loqmanali/semantics_agent/ci.yml?branch=main&label=CI" alt="CI"></a>
<a href="LICENSE"><img src="https://img.shields.io/github/license/loqmanali/semantics_agent?label=" alt="license: MIT"></a>
</p>

<p align="center">
<a href="#install">Install</a> ·
<a href="#how-it-works">How it works</a> ·
<a href="#benchmark">Benchmark</a> ·
<a href="#safety">Safety</a>
</p>

## Install

**1. Add the package to your app:**

```sh
flutter pub add semantics_agent
```

**2. Install it before `runApp`:**

```dart
void main() {
  SemanticsAgent.install(); // debug and profile only
  runApp(const MyApp());
}
```

**3. Give your agent the tools.** In Claude Code, install the plugin. It bundles the MCP server and a skill that teaches the agent to use it:

```sh
claude plugin marketplace add loqmanali/semantics_agent
claude plugin install semantics-agent@loqman-flutter
```

Or install the MCP server as a command and register it by hand:

```sh
dart pub global activate semantics_agent_mcp
claude mcp add semantics-agent -- semantics_agent_mcp
```

Add `-s user` to register it for every project. `semantics_agent_mcp` (in `~/.pub-cache/bin`) must be on the `PATH` that Claude Code starts with. For the plugin, `dart` must be on it instead, or set `FLUTTER_ROOT`, or have `flutter` on the `PATH`. The plugin's launcher runs `dart pub get` on first start.

## Benchmark

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/readme/ledger-dark.svg">
    <img src=".github/readme/ledger-light.svg" alt="Tokens to finish one settings screen, median of 3 runs: marionette 779.0k (2026-12-01), tapir 486.0k, semantics_agent 78.1k (package 0.1.5, same day as tapir, 2026-12-07), and last, an upper bound that is not a tool (hand-written code per screen) 73.0k (2026-12-01). semantics_agent used 6.2 times fewer tokens and cost 4.3 times less than tapir, in 5 calls against 32." width="560">
  </picture>
</p>

Median of 3 runs on one settings screen, with one model (Sonnet through Claude Code), in a macOS debug build. The semantics_agent and tapir bars were measured the same day, 2026-12-07: semantics_agent 0.1.5 with its code run from source (the code of the 0.1.5 release), tapir 1.1.0 from pub.dev. The table also keeps the 2026-12-04 pair (the published 0.1.4 and tapir); the marionette and upper-bound rows are from 2026-12-01. The last row is not a competitor: it is our own earlier study prototype, an upper bound that needs declarations written by hand for every screen (see the table below). [Method, caveats and how to rerun it](benchmark/README.md).

<details>
<summary>The full table</summary>

| Driver | Calls | Text read | Seconds | Tokens | Cost | Correct |
|---|---|---|---|---|---|---|
| marionette 0.7.0 (widget tree, taps, screenshots), 2026-12-01 | 31 | 26.1k | 65 | 779.0k | $0.206 | 2/3 |
| tapir 1.1.0 (semantics tree, taps), 2026-12-07 | 32 | 15.2k | 81 | 486.0k | $0.153 | 3/3 |
| tapir 1.1.0 (semantics tree, taps), 2026-12-04 | 32 | 12.6k | 81 | 477.5k | $0.130 | 3/3 |
| **semantics_agent 0.1.5 (no declarations), its code run from source, 2026-12-07** | 5 | 3.6k | 32 | 78.1k | $0.035 | 3/3 |
| **semantics_agent 0.1.4, published package (no declarations), 2026-12-04** | 11 | 5.5k | 41 | 119.8k | $0.049 | 3/3 |
| *upper bound: our study prototype, declarations hand-written per screen, 2026-12-01* | *4* | *1.5k* | *20* | *73.0k* | *$0.034* | *3/3* |

The last row is not a tool you can use. It is the earlier study prototype in which a developer writes declarations of the state and actions for each screen. It is here to show how close a zero-code approach gets: 5 calls against 4 with 0.1.5. semantics_agent needs no declarations, and the declaring prototype was never shipped.

Results and every caveat: [benchmark/RESULTS.md](benchmark/RESULTS.md).

</details>

## How it works

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/readme/tree-dark.svg">
    <img src=".github/readme/tree-light.svg" alt="An illustrative sign-in screen next to the list the agent reads from it: n1 textField Email value ana@acme.test, n2 textField Password value (hidden, 11 characters) obscured=true, n3 switch Auto renew on=true, n4 button Save. The section= fields are left out." width="560">
  </picture>
</p>

A Flutter app already describes itself to screen readers: a semantics tree of fields, switches and buttons, with labels and states. semantics_agent reads that tree and gives the agent a short list of what is on screen. The agent then sends one batched `act` call with every step it can plan (set a field, flip a switch, press a button, pick a menu item, scroll to find a row) and gets back what changed, including what appeared, like a dialog or a new screen. The first call finds the running app by asking the Dart Tooling Daemon, so you rarely need `connect` or an address.

## Use

Start the app with `flutter run` (or `flutter run --profile`) and ask your agent to check it. There is no connect step: `snapshot`, `query` and `act` ask the Dart tooling daemons on this machine for running apps that called `install()`. One app: they connect, say which, and go on. Several: they connect to none and list them, because `act` presses real buttons; call `connect` with the address of the one you want. When the app is started again (a new `flutter run`), the next call reconnects by itself and says that refs from before are no longer valid. After a hot restart, take a new snapshot.

| Tool | What it does |
|---|---|
| `connect` | Picks an app by the VM service address `flutter run` prints, when several run, or switches to another. The other tools connect by themselves when one app runs. |
| `snapshot` | Lists the components on screen, one per line: ref, kind, "label", then fields like `value=`, `section=`, `on=`, and actions only when not the kind's usual ones. |
| `query` | Finds components by text, for when `act` could not find one or a section is long. |
| `act` | Runs a batch of steps in order and stops at the first failure: `setValue`, `setChecked`, `press`, `scrollUp`, `scrollDown`, `expect`, `expectGone`. Returns what changed, what appeared, and every field's value when a step fails. |

## In a real app

On a production B2B app (not named here), an agent signed in and worked through the settings, driven only by these tools. On 0.1.0 that took 47 calls, 27.7k characters of tool output and 5 failed acts. On 0.1.1, after the fixes the first run found, it took 10 calls, 8.2k characters and 2 failed acts (both were the driver's own mistakes). Arabic labels were read exactly. Notes and the bugs it found: [docs/2026-12-01-real-app-trial.md](docs/2026-12-01-real-app-trial.md).

## Safety

- **Release builds do nothing.** `SemanticsAgent.install` returns at once when `kReleaseMode` is true: no extensions, and no semantics switched on by this package.
- **You can veto any step.** `SemanticsAgent.install(allow: (action) => ...)` is asked before every step with the resolved component (`ref`, `kind`, `label`, `action`, `args`). Return `false` and the step fails with "The app refused", and the agent is told to stop.
- **Obscured fields stay in the app.** Their values come back as `(hidden, N characters)`. This holds only for fields the app marks as obscured; a custom PIN input that does not is echoed back, so mark it.
- Do not point an agent at an app connected to a production backend. Use a local or test backend and test accounts.

<details>
<summary>What it cannot do</summary>

- **Closed dropdowns and menus.** Their options are not in the tree until opened. `setValue` on a dropdown, and `press` with a menu-item text, open the control and pick by label; a wrong label fails, lists what is shown, and closes the control again.
- **Unbuilt tabs and rows.** Only what is built exists. Another tab's content is invisible until the tab is pressed (a step), and rows of a long lazy list are found by scrolling during `act`, not listed.
- **Native OS dialogs.** Alerts drawn by the operating system are not in the semantics tree and cannot be seen or dismissed here.
- **Mark a step as needing a person.** The app cannot say "ask the user first" other than by `allow` refusing.
- **Tell an agent's change from a user's.** The app's own callbacks run the same either way.
- **Plain text.** Static text is used as a heading for what follows, or as a row's text; it is not listed as a component by itself.
- Anything a widget does not expose in its semantics is invisible to it.

</details>

## Tests

```sh
cd packages/semantics_agent && flutter test            # fixture screens
cd packages/semantics_agent_mcp && dart test -x slow   # server without an app
cd packages/semantics_agent_mcp && tool/e2e.sh         # launches example/ on macOS, drives it, stops it
```

`example/` is a small macOS app that uses the package; the end-to-end test drives it. Issues and pull requests are welcome: please run the tests above first.

## License

[MIT](LICENSE)
