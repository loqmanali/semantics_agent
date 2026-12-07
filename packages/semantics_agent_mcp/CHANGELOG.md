# Changelog

## 0.1.5

P13.2 `snapshot`, `query` and `act` connect by themselves when not connected (one app: connect, with a first line `Connected to <app>.` or, after the app went away, `Reconnected to <app>; refs from before are no longer valid.`; several or none: the same errors as `connect`). On that reconnect, an `act` that names a ref like `n12` is not sent: refs from the old run may name other components; labels go through. Discovery is injectable for tests. P13.3 The `disconnect` tool is removed. P13.4 The `connect`, `act` and `snapshot` descriptions and the server instructions say so. The server reports version 0.1.5.

P14 The `snapshot`, `query` and `act` descriptions describe the line form, `more: N`, and `values` only on a failed act. The server passes the app's text through unchanged.

P16 The `act` description says a path's sections may be named by their words in any order, and an item by part of its words when only one item holds them.

P17 The `act` description names `expectGone` and says it does not switch tabs.

P18 Benchmark (`package` arm of the repository's benchmark, this code run from source), median of 3 on 2026-12-07: 5 calls, 78.1k tokens and $0.035, 3/3 correct, against 11 calls, 119.8k tokens and $0.049 for the published 0.1.4 on 2026-12-04 (n=3 each, different days; Sonnet through Claude Code).

## 0.1.4

Version bump only, to match `semantics_agent` (spec P8). No code change.

## 0.1.3

P7 `connect` takes `uri` as optional and finds the app itself through the Dart tooling daemons: one match connects and names the app, several connect to none and are listed, none is an error. No new dependency. The `connect` description and the server instructions say so. The server reports version 0.1.3.

## 0.1.2

P6.4 The `act` and `snapshot` descriptions say refs last only within one app run. Schemas unchanged. The server reports version 0.1.2.

## 0.1.1

Fixes from the first real-app trial (spec P5; `docs/2026-12-01-real-app-trial.md`).

- P5.4 The `act` and `snapshot` descriptions document `nNN` refs from a snapshot as `ref` values, and `scrollUp`/`scrollDown` on a list's ref. Schemas unchanged.

## 0.1.0

First version, ported from the study's prototype (kept in `benchmark/`).

- `semantics_agent`: `SemanticsAgent.install({allow})`; extensions `ext.semantics_agent.snapshot` and `ext.semantics_agent.invoke`; no-op in release builds. Snapshot, query and batched act (3 s frame give-up, stop at first failure, diff and values). `allow` per step. Every render view is read (the prototype read the first only); with several views each component carries `view`.
- `semantics_agent_mcp`: MCP over stdio with `connect`, `snapshot`, `query`, `act`, `disconnect` (`dart_mcp` 0.5.2, `vm_service` 15.4.0, both pinned). Tool descriptions and schemas are the study's, with edits: `query`'s example kind is `combobox` (the reader has no `select`), `snapshot` mentions `view`, and two phrases tied to a form's save were trimmed from `act`.
- Tests: fixture screens in the package, server tests without an app, and an end-to-end script against `example/` on macOS.
