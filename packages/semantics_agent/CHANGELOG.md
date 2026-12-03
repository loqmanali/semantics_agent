# Changelog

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
