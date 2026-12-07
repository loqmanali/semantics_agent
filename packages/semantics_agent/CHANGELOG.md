# Changelog

## 0.1.5

P13.1 `act` returns `appeared`, the entries that were not on screen when the call began (snapshot form, at most 50, `more` for the rest), on success and on failure, and only when something appeared. An obscured field in it shows `(hidden, N characters)`. The diff, values and hidden-text helpers moved from `bridge.dart` to `report.dart`; behaviour unchanged.

P14 Smaller replies. `snapshot()` and `query()` return text, one line per component (`line()` in `report.dart`; `Entry.toJson` is gone), and `appeared` holds the same lines. The extension passes that text through as it is; act and errors stay JSON. An obscured value is `value=(hidden, N characters)` everywhere and is not searched by `query`. A successful act has no `values`. A step that names nothing lists at most 20 names, those sharing a word with it first (any script), then `and N more`. Snapshot size: example 390 to 158 characters, largest fixture screen 1576 to 862.

P15 A query with no match, and an empty snapshot, say so in words. `appeared` compares by identity (`kind|label|row|section`), not ref. A press with an item or a combobox setValue that misses its item closes the menu or list it opened (dismiss / collapse) before failing; `canDo`, `nameOf` and `match` moved to `match.dart`.

P16 `pickable()` (in `match.dart`) finds an item by exact label, else the one new item whose label holds every word of the text; `changed` is the label pressed. `match()` has a last tier for paths: label exact, section words in any order. `wordsOf()` is the one word splitter (any script). `onScreen()` shows a label's row text, `Show menu (Ada Okafor)`; a failed search says whether every list was scrolled to its ends; a closed menu or list is named in the message.

P17 `expectGone`: passes when nothing matches the ref after every list on screen was scrolled to its ends; fails naming what matched (`"X" is on screen: Section > Show menu (X).`) or when the scroll limit was hit. `allow` is asked as for `expect`, with the ref as written. The scroll loop moved from `_find` to `_search`, which both use; the failure texts moved to `report.dart`.

P18 Benchmark (`package` arm of the repository's benchmark, this code run from source), median of 3 on 2026-12-07: 5 calls, 78.1k tokens and $0.035, 3/3 correct, against 11 calls, 119.8k tokens and $0.049 for the published 0.1.4 on 2026-12-04 (n=3 each, different days; Sonnet through Claude Code).

## 0.1.4

P8.1 The settle wait calls `scheduleForcedFrame()` when `SchedulerBinding.framesEnabled` is false, instead of `scheduleFrame()` (a no-op then), so a hidden window no longer stalls each wait for 3 s. Test: a hidden window settles in under 1 s.

## 0.1.3

Version bump only, to match the plugin (spec P7.4). No code change.

## 0.1.2

Version bump only, to match the plugin (spec P6.5). No code change.

## 0.1.1

Fixes from the first real-app trial (spec P5; `docs/2026-12-01-real-app-trial.md`).

- P5.1 `setValue` on an obscured field no longer fails: the masked read-back is checked by length, and not at all when nothing readable comes back.
- P5.2 Any node with a selected state reports `selected` (true or false), not only tabs.
- P5.3 The text of an obscured field never leaves the app: `changed`, `diff`, `values`, error messages and the `allow` request show `(hidden, N characters)`. `expect` on an obscured field fails with "A hidden field cannot be checked."

## 0.1.0

First version, ported from the study's prototype (kept in `benchmark/`).

- `semantics_agent`: `SemanticsAgent.install({allow})`; extensions `ext.semantics_agent.snapshot` and `ext.semantics_agent.invoke`; no-op in release builds. Snapshot, query and batched act (3 s frame give-up, stop at first failure, diff and values). `allow` per step. Every render view is read (the prototype read the first only); with several views each component carries `view`.
- `semantics_agent_mcp`: MCP over stdio with `connect`, `snapshot`, `query`, `act`, `disconnect` (`dart_mcp` 0.5.2, `vm_service` 15.4.0, both pinned). Tool descriptions and schemas are the study's, with edits: `query`'s example kind is `combobox` (the reader has no `select`), `snapshot` mentions `view`, and two phrases tied to a form's save were trimmed from `act`.
- Tests: fixture screens in the package, server tests without an app, and an end-to-end script against `example/` on macOS.
