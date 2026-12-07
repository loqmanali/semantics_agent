// spec: P1.3, P5.3, P13.1 what an act call reports back: the per-step diff,
// every field's value, and the components that appeared during the call.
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

/// spec: P13.1 the entries of [now] that were not on screen at [start], as
/// snapshot entries: at most 50, with `more` counting the rest. Nothing when
/// nothing appeared, or when the call never read the screen ([start] null).
Map<String, Object?> appeared(Set<int>? start, List<Entry> now) {
  if (start == null) return const {};
  final fresh = now.where((e) => !start.contains(e.id)).toList();
  if (fresh.isEmpty) return const {};
  return {
    'appeared': [
      for (final e in fresh.take(50))
        {
          ...e.toJson(),
          // spec: P5.3 an obscured field shows as hidden, whatever the app put
          // in its semantics value.
          if (e.state['obscured'] == true && (e.value ?? '').isNotEmpty)
            'value': hidden(e.value!.length),
        },
    ],
    if (fresh.length > 50) 'more': fresh.length - 50,
  };
}
