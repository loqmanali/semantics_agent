// spec: P1.3, P5.3, P13.1, P14 what the bridge says back: one line per
// component, the per-step diff, every field's value, the components that
// appeared during an act, and what is on screen when a step names nothing.
import 'dart:convert';

import 'match.dart';
import 'reader.dart';

// spec: P5.3 the one form an obscured field's text takes outside the app.
String hidden(int length) => '(hidden, $length characters)';

String jsonKey(Entry e) =>
    '${e.kind}|${e.label}|${e.value}|${e.state}|${e.row}';

String show(Entry e) => e.state['obscured'] == true
    ? hidden((e.value ?? '').length)
    : e.value ??
          (e.state['on'] ?? e.state['checked'] ?? e.state['selected'] ?? '')
              .toString();

/// What changed on screen: entries whose value or state moved, and how many
/// came or went.
List<String> diff(Map<int, String> before, List<Entry> after) {
  final out = <String>[];
  final ids = <int>{};
  var added = 0;
  for (final e in after) {
    ids.add(e.id);
    final was = before[e.id];
    if (was == null) {
      added++;
    } else if (was != jsonKey(e)) {
      out.add('${e.label.isEmpty ? e.kind : e.label}: ${show(e)}');
    }
  }
  final gone = before.keys.where((id) => !ids.contains(id)).length;
  if (added > 0) out.add('$added appeared');
  if (gone > 0) out.add('$gone went');
  return out.take(8).toList();
}

/// Every field's state after a call.
List<String> values(List<Entry> all) => [
  for (final e in all.where(
    (e) => const {
      'textField',
      'combobox',
      'switch',
      'checkbox',
      'radio',
      'slider',
      'tab',
    }.contains(e.kind),
  ))
    '${e.section.isEmpty ? '' : '${e.section.join(' > ')} > '}${e.label.isEmpty ? e.kind : e.label}: ${show(e)}',
];

// The actions a kind has unless it says otherwise; other kinds (list,
// slider) always show theirs. spec: P14.1
const _usual = {
  'button': 'press',
  'link': 'press',
  'menuitem': 'press',
  'tab': 'press',
  'radio': 'press',
  'dialog': 'press',
  'menu': 'press',
  'textField': 'setValue, clear',
  'combobox': 'setValue, press',
  'switch': 'setChecked, press',
  'checkbox': 'setChecked, press',
  'header': '',
  'text': '',
};

const _states = [
  'on',
  'checked',
  'selected',
  'open',
  'focused',
  'disabled',
  'readOnly',
  'obscured',
  'scroll',
];

/// spec: P14.1, P14.2 one component as one line: ref, kind, the label, then
/// key=value fields, then [actions] when they are not the kind's usual ones.
/// Text from the app is JSON-quoted, so it can neither break the line nor
/// pass for a field; what the bridge writes (states, numbers, the hidden
/// form of an obscured value) is bare. Empty fields are left out.
String line(Entry e) {
  final value = e.value ?? '';
  final actions = e.actions.join(', ');
  return [
    e.ref,
    e.kind,
    if (e.label.isNotEmpty) jsonEncode(e.label),
    if (e.view != null) 'view=${e.view}',
    if (e.extra.isNotEmpty) 'detail=${jsonEncode(e.extra.join(' | '))}',
    if (value.isNotEmpty)
      'value=${e.state['obscured'] == true ? hidden(value.length) : jsonEncode(value)}',
    if (e.row.isNotEmpty) 'row=${jsonEncode(e.row.join(' | '))}',
    if (e.section.isNotEmpty) 'section=${jsonEncode(e.section.join(' > '))}',
    for (final s in _states)
      if (e.state[s] case final v?) '$s=$v',
    if (e.total != null) 'total=${e.total}',
    if (e.text.isNotEmpty) 'text=${jsonEncode(e.text.join(' | '))}',
    if (_usual[e.kind] != actions) '[$actions]',
  ].join(' ');
}

/// spec: P15.2 what makes a component the same one after a rebuild: Flutter
/// gives rebuilt nodes new ids, so the ref is not it, nor value or state.
String identity(Entry e) => '${e.kind}|${e.label}|${e.row}|${e.section}';

/// spec: P13.1, P15.2 the entries of [now] whose identity was not on screen
/// at [start], as snapshot lines: at most 50, with `more` counting the rest.
/// Nothing when nothing appeared, or when the call never read the screen
/// ([start] null).
Map<String, Object?> appeared(Set<String>? start, List<Entry> now) {
  if (start == null) return const {};
  final fresh = now.where((e) => !start.contains(identity(e))).toList();
  if (fresh.isEmpty) return const {};
  return {
    'appeared': [for (final e in fresh.take(50)) line(e)],
    if (fresh.length > 50) 'more': fresh.length - 50,
  };
}

/// spec: P14.1, P15.1 a snapshot's text; never empty.
String snapshotText(List<Entry> all) =>
    all.isEmpty ? 'Nothing on screen.' : all.map(line).join('\n');

/// spec: P14.1, P15.1 a query's text: up to 50 of [found] from [from], then
/// `more: N`; never empty, and a miss says what was searched.
String queryText(List<Entry> found, int from) {
  if (found.isEmpty) {
    return 'No match among what is built on the screen now. Rows of a long '
        'list scrolled out of view are not searched; act and expect find '
        'them by scrolling.';
  }
  final page = found.skip(from).take(50).toList();
  if (page.isEmpty) return 'Nothing from $from on: ${found.length} matched.';
  final more = found.length - from - page.length;
  return [...page.map(line), if (more > 0) 'more: $more'].join('\n');
}

/// spec: P14.4 what is on screen, for a step that named nothing: those that
/// share a word with [ref] (in their label or row) first, at most 20, then
/// "and N more". A label with row text shows it too, "Show menu (Ada)", so
/// one generic label on many rows tells them apart (spec: P16.3).
String onScreen(String ref, List<Entry> all) {
  final words = wordsOf(ref);
  bool shares(Entry e) =>
      [e.label, ...e.row].any((s) => wordsOf(s).any(words.contains));
  final shown = all.where((e) => e.kind != 'list').toList();
  final ordered = [...shown.where(shares), ...shown.where((e) => !shares(e))];
  return [
    for (final e in ordered.take(20))
      e.label.isEmpty
          ? (e.row.isEmpty ? e.kind : e.row.first)
          : e.row.isEmpty
          ? e.label
          : '${e.label} (${e.row.first})',
    if (ordered.length > 20) 'and ${ordered.length - 20} more',
  ].join(', ');
}

/// spec: P16.3 a step's name that nothing on screen holds, with how far the
/// lists were searched.
String notFound(
  String ref,
  String action,
  List<Entry> all,
  int scrolls,
  bool capped,
) =>
    'No component "$ref" that can $action. On screen: ${onScreen(ref, all)}.'
    '${scrolls == 0
        ? ''
        : capped
        ? ' Lists were scrolled $scrolls times, not to their ends.'
        : ' Every list on screen was scrolled to its ends: it is not on this screen.'}';

/// spec: P17.1 what an expectGone found: each one with where it is and, for
/// a generic label, its row text (as in [onScreen]).
String stillThere(String ref, List<Entry> hit) =>
    '"$ref" is on screen: ${[for (final e in hit) e.label.isNotEmpty && e.row.isNotEmpty ? '${nameOf(e)} (${e.row.first})' : nameOf(e)].join(', ')}.';

/// spec: P17.1 an expectGone that stopped scrolling before the lists' ends.
String notProven(String ref, int scrolls) =>
    'Lists were scrolled $scrolls times without reaching their ends, so "$ref" '
    'is not proven gone.';
