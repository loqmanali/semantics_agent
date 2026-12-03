# First real-app trial (P4)

Date: 2026-12-01. A production B2B app (private; not named here), on an uncommitted trial branch, iOS 18.6 simulator, local backend. Driven only through the MCP server.

Result: signed in as a QA admin, set up the test PIN, opened Account settings, switched Arabic→English and Light→Dark, then restored both. Confirmed by three simulator screenshots. 47 calls, 27.7k characters, 5 failed acts. Reaching Settings took about 20 calls (no deep link, a scrolled "More" list).

Arabic labels read exactly. Refs stayed stable across the language switch.

## Package bugs found (verified in the code)

1. `setValue` on an obscured field always fails: `lib/src/bridge.dart` compares the read-back value, which is bullets, with the text set.
2. Selected state is dropped for buttons: `lib/src/reader.dart` reads `isSelected` only for tabs, so segmented selectors never say which option is on (the app sets `selected`).
3. `act` echoes typed values in `changed`, including PINs.
4. The tool text does not document `nNN` refs or `scrollUp`/`scrollDown` on a list.

## Gaps (not bugs)

- Native iOS alerts are invisible to semantics, and can't be seen or dismissed.
- A theme change alters no semantics, so `act` returns an empty diff.
- Static row values (the subtitle under "Language") are not listed. A switch labelled only by its row has an empty label.
- Placeholder-only text fields are labelled by the placeholder.
- Identical labels (two "More" buttons) need the ref; the ambiguity hint suggests the same path for both.
- A failed act's auto-scroll leaves the list at the top and invalidates refs.

## Second run on 0.1.1 (2026-12-02)

Fresh install on the same simulator, same task. 10 calls (1 connect, 4 snapshot, 4 act, 1 disconnect), 8,173 characters, 2 failed acts, against 47 calls, 27.7k characters and 5 failed acts in the first run. Both failures were the driver's own: the keychain survives uninstall, so the PIN unlock screen showed instead of PIN setup; and a ref was reused from the first run.

- P5.1 and P5.3: the password step succeeded and came back as `(hidden, 9 characters)`.
- P5.2: language and theme options report `selected`, and a theme change now shows in the diff (`فاتح: false`, `داكن: true`).
- A single act did: press the More tab, press Settings (found by scrolling), press Dark, press English. Name-resolved steps after navigation work.
- Secrets: no file from the run holds the password or the PIN, except the PIN echoed once (see below), which was scrubbed by hand.

New findings:

1. The app's PIN field is not marked obscured in its semantics, so the package cannot hide it and `changed` echoes the PIN. This is an app-side gap. The package cannot tell such a field apart.
2. `nNN` refs last only within one app run. The tool text should say so.
3. The two "المزيد" buttons are still ambiguous by name.
