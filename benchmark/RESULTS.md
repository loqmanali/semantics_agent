# Benchmark results

Last updated: 2026-12-07. Method and rerun instructions: [README.md](README.md). Raw logs are not published; a rerun writes them to `bench/runs/<arm>/<n>/` and `node bench/results.mjs` prints the table.

Model: `claude-sonnet-5-5` (the 2026-12-04 and 2026-12-07 runs; read from the run logs) through Claude Code, same task and system prompt, one command tool, macOS debug build. Runs 2-4 per arm on the fixed build; run 1 was a pilot on a build with a dropdown bug and is excluded.

| Arm | Date | Calls (incl. done) | Text read | Seconds | Tokens | Cost | Correct |
|---|---|---|---|---|---|---|---|
| **package: this repository's 0.1.5 code (P13-P17, commit 2f4bb35), from source** | 2026-12-07 | 5 | 3.6k | 32 | 78.1k | $0.035 | 3/3 |
| tapir 1.1.0 (semantics tree, taps), rerun | 2026-12-07 | 32 | 15.2k | 81 | 486.0k | $0.153 | 3/3 |
| **package: published `semantics_agent` 0.1.4 + `semantics_agent_mcp` 0.1.4** | 2026-12-04 | 11 | 5.5k | 41 | 119.8k | $0.049 | 3/3 |
| tapir 1.1.0 (semantics tree, taps), rerun | 2026-12-04 | 32 | 12.6k | 81 | 477.5k | $0.130 | 3/3 |
| marionette 0.7.0 (widget tree, taps, screenshots) | 2026-12-01 | 31 | 26.1k | 65 | 779.0k | $0.206 | 2/3 |
| tapir 1.1.0 (semantics tree, taps) | 2026-12-01 | 36 | 14.2k | 100 | 525.3k | $0.140 | 3/3 |
| bridge prototype (upper bound, not a tool: declarations hand-written per screen, batched `act`) | 2026-12-01 | 4 | 1.5k | 20 | 73.0k | $0.034 | 3/3 |
| semantics bridge (B3.5: the prototype the package was ported from, no declarations, batched `act`) | 2026-12-01 | 8 | 4.3k | 38 | 115.1k | $0.052 | 3/3 |

Medians of 3. The 2026-12-01 study: 15 runs, about $1.93. The 2026-12-04 runs (package x3, tapir x3, no pilot): $0.606 (package $0.196, tapir $0.410). The 2026-12-07 runs (package x3, tapir x3, no pilot): $0.600 (package $0.145, tapir $0.454).

2026-12-04 runs, one by one (calls, text read, seconds, tokens, cost): package 13 / 5.5k / 43 / 161.1k / $0.098; 11 / 6.2k / 41 / 115.6k / $0.049; 9 / 4.7k / 35 / 119.8k / $0.049. tapir 32 / 14.0k / 107 / 480.5k / $0.164; 32 / 11.8k / 81 / 477.5k / $0.130; 28 / 12.6k / 67 / 397.8k / $0.116. All six saved correctly.

2026-12-07 runs (P18, package code 0.1.5 from source, $0.145 in all), one by one: 5 / 3.6k / 30 / 77.9k / $0.075; 5 / 3.6k / 32 / 78.1k / $0.035; 6 / 3.0k / 38 / 90.5k / $0.035. All three saved correctly, with no failed step. Tapir 1.1.0 the same day ($0.454 in all): 31 / 14.6k / 70 / 465.0k / $0.164; 32 / 15.8k / 81 / 486.0k / $0.137; 37 / 15.2k / 153 / 564.3k / $0.153. All three saved correctly.

## Reading

The 0.1.5 code (P13-P17: what appeared is listed after each act, one line per component, close guesses, `expectGone`) took the same task in 5 calls instead of 11, 78.1k tokens instead of 119.8k (35% fewer) and $0.035 instead of $0.049 (29% less), all runs correct, on a different day from the 0.1.4 runs (n=3). Run 1 cost twice the others with about the same tokens. The harness still connects before every tool (P18.2), so the auto-connect of P13.2 is not in these numbers. Against tapir 1.1.0 rerun the same day (2026-12-07, n=3), the 0.1.5 code used 6.2x fewer tokens (78.1k against 486.0k) and cost 4.3x less ($0.035 against $0.153; ratio of the unrounded medians), with 5 calls against 32 and all runs correct.

On 2026-12-04, the published package (0.1.4), with zero app changes beyond one install line, used 4.0x fewer tokens (119.8k against 477.5k) and cost 2.7x less ($0.049 against $0.130) than the best existing tool (tapir) on the same day, with 11 calls against 32 and all runs correct. The prototype's ratios on 2026-12-01 were 4.6x on tokens and 2.7x on cost, so the cost ratio held and the token ratio is lower (tapir used fewer tokens on 2026-12-04 than on 2026-12-01, 477.5k against 525.3k). The 0.1.4 package was slightly worse than its prototype in absolute terms: median 11 calls against 8, 119.8k tokens against 115.1k, $0.049 against $0.052 (different days, n=3; package run 1 alone took 13 calls and $0.098 after a wrong menu label). Hand declarations (the upper bound, measured 2026-12-01 only) would have added a further 1.6x on tokens to 0.1.4; against the 0.1.5 code the gap is 1.1x (78.1k against 73.0k, different days). What the generic layer cannot do: show options of a closed dropdown or menu, reach unbuilt tabs or rows without acting, mark a step as needing a person, or tag changes as agent-made (the app's callbacks cannot tell an agent from a user). Suggested package shape: semantics by default, optional declarations where those matter.

## Caveats

- n=3 per arm, one screen, one model.
- The package arm drives a `semantics_agent_mcp` server over MCP stdio (`bench/mcp.mjs`): the published 0.1.4 on 2026-12-04, the 0.1.5 code from source on 2026-12-07; one short-lived server per command, connecting to the app by its address first. The tool list the model reads is the server's own `tools/list`, and the text it reads is the package's own. The 2026-12-04 and 2026-12-07 runs were made on different days from the older rows and from each other; within each of those dates, package and tapir are same-day.
- The task prompt (`bench/task.mjs`) still calls the tools "the published semantics_agent_mcp server's tools" in the 2026-12-07 runs, which ran the 0.1.5 code from source. It was left unchanged so the runs stay comparable.
- The bridge's declarations were written by hand over this screen's model. A real app would pay that cost per screen unless the package derives declarations from standard widgets. This is the open design question.
- Marionette run 2 failed with no save: the app stopped responding to its taps after the name was entered. Cause not investigated; counted as a failure.
- Tapir agents could not read switch on/off state from its snapshot in any run; they trusted `set_checkbox`. Flutter does expose it (`SwitchListTile` semantics carry `isToggled`, probe 2026-12-01); tapir 1.1.0's snapshot drops it (`ext_snapshot.dart` `_roleFor` never tests `isToggled`, so a switch prints as `button`). Our harness passes tapir's output unchanged.
- Marionette run 2: calls were sequential and every call succeeded, but the rendered frame stayed at the start state (three identical screenshots) while the widget tree had "Atlas". Most likely the window stopped producing frames; not proven.
- Runs used the author's normal Claude Code setup, with project settings isolated (`--setting-sources project`; no CLAUDE.md, skills or MCP loaded; first-turn prefix about 10.7k tokens). Same for every arm; effect on behaviour unverified.
- Tapir time includes about 1.2 s of `dart run` startup per call.
- Prompt sizes differ (marionette about 11.7k chars, bridge 5.7k, tapir 3.5k); "Text read" counts tool output only.
- The bridge's tool text comes from an earlier in-house tool set, and mentions features the prototype does not have (`offPage`, `pending`).
