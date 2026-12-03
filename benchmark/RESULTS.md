# Benchmark results

Last updated: 2026-12-01. Method and rerun instructions: [README.md](README.md). Raw logs are not published; a rerun writes them to `bench/runs/<arm>/<n>/` and `node bench/results.mjs` prints the table.

Sonnet through Claude Code, same task and system prompt, one command tool, macOS debug build. Runs 2-4 per arm on the fixed build; run 1 was a pilot on a build with a dropdown bug and is excluded.

| Arm | Calls (incl. done) | Text read | Seconds | Tokens | Cost | Correct |
|---|---|---|---|---|---|---|
| marionette 0.7.0 (widget tree, taps, screenshots) | 31 | 26.1k | 65 | 779.0k | $0.206 | 2/3 |
| tapir 1.1.0 (semantics tree, taps) | 36 | 14.2k | 100 | 525.3k | $0.140 | 3/3 |
| bridge prototype (upper bound, not a tool: declarations hand-written per screen, batched `act`) | 4 | 1.5k | 20 | 73.0k | $0.034 | 3/3 |
| semantics bridge (B3.5: generic, derived from the semantics tree, batched `act`, no declarations) | 8 | 4.3k | 38 | 115.1k | $0.052 | 3/3 |

Medians of 3. Total spent on all 15 runs: about $1.93.

## Reading

A generic layer with zero app changes gets most of the gain: about 4.6x fewer tokens and 2.7x cheaper than the best existing tool (tapir), all runs correct. Hand declarations add a further 1.6x on tokens. What the generic layer cannot do: show options of a closed dropdown or menu, reach unbuilt tabs or rows without acting, mark a step as needing a person, or tag changes as agent-made (the app's callbacks cannot tell an agent from a user). Suggested package shape: semantics by default, optional declarations where those matter.

## Caveats

- n=3 per arm, one screen, one model.
- The bridge's declarations were written by hand over this screen's model. A real app would pay that cost per screen unless the package derives declarations from standard widgets. This is the open design question.
- Marionette run 2 failed with no save: the app stopped responding to its taps after the name was entered. Cause not investigated; counted as a failure.
- Tapir agents could not read switch on/off state from its snapshot in any run; they trusted `set_checkbox`. Flutter does expose it (`SwitchListTile` semantics carry `isToggled`, probe 2026-12-01); tapir 1.1.0's snapshot drops it (`ext_snapshot.dart` `_roleFor` never tests `isToggled`, so a switch prints as `button`). Our harness passes tapir's output unchanged.
- Marionette run 2: calls were sequential and every call succeeded, but the rendered frame stayed at the start state (three identical screenshots) while the widget tree had "Atlas". Most likely the window stopped producing frames; not proven.
- Runs used the author's normal Claude Code setup, with project settings isolated (`--setting-sources project`; no CLAUDE.md, skills or MCP loaded; first-turn prefix about 10.7k tokens). Same for every arm; effect on behaviour unverified.
- Tapir time includes about 1.2 s of `dart run` startup per call.
- Prompt sizes differ (marionette about 11.7k chars, bridge 5.7k, tapir 3.5k); "Text read" counts tool output only.
- The bridge's tool text comes from an earlier in-house tool set, and mentions features the prototype does not have (`offPage`, `pending`).
