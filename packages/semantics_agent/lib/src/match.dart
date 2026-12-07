// spec: P1.4, P16 how a step's ref names a component (by ref, path, label,
// row text or kind, among those that can do the step's action), and how an
// item's text names a menu item, dialog button or option.
import 'reader.dart';

/// Words in any script: split on what is neither a letter nor a digit.
Set<String> wordsOf(String s) => s
    .toLowerCase()
    .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
    .where((w) => w.isNotEmpty)
    .toSet();

/// Whether [label] holds every word of [text] (and [text] has one).
bool holdsAll(String label, String text) {
  final want = wordsOf(text);
  return want.isNotEmpty && want.every(wordsOf(label).contains);
}

bool canDo(Entry e, String action) => switch (action) {
  'setValue' ||
  'clear' ||
  'setChecked' ||
  'press' ||
  'increase' ||
  'decrease' ||
  'scrollUp' ||
  'scrollDown' ||
  'dismiss' => e.actions.contains(action),
  _ => true, // expect
};

String nameOf(Entry e) => [
  if (e.view != null) 'view ${e.view}: ',
  if (e.section.isNotEmpty) '${e.section.join(' > ')} > ',
  e.label.isEmpty ? e.row.join(' | ') : e.label,
].join();

/// Entries matching [ref]: by ref, by path ("Section > Label"), label, row
/// text, or kind; last, a path whose label part is exact and whose sections
/// hold every word of the parts before it, in any order (spec: P16.2).
List<Entry> match(List<Entry> all, String ref, String action) {
  final r = ref.trim().toLowerCase();
  final parts = r.split(' > ');
  final tiers = <bool Function(Entry)>[
    (e) => e.ref == r,
    (e) {
      if (e.label.isEmpty) return false;
      final full = e.path.toLowerCase();
      return full == r || full.endsWith(' > $r');
    },
    (e) => e.label.toLowerCase() == r,
    (e) => e.row.any((l) => l.toLowerCase() == r),
    (e) => e.kind.toLowerCase() == r,
    if (parts.length > 1)
      (e) =>
          e.label.toLowerCase() == parts.last.trim() &&
          holdsAll(
            e.section.join(' '),
            parts.sublist(0, parts.length - 1).join(' '),
          ),
  ];
  for (final t in tiers) {
    final hit = all.where(t).toList();
    final doable = hit.where((e) => canDo(e, action)).toList();
    if (doable.isNotEmpty) return doable;
  }
  return const [];
}

/// spec: P1.4, P16.1 the items [text] names among what a step opened: inside
/// [scope], or else new since [before]. An exact label first (an old one
/// too, when no new one has it); with none, the new items whose label holds
/// every word of [text]. An exact label always wins.
List<Entry> pickable(
  List<Entry> all,
  String text,
  Set<int> before,
  Entry? scope,
) {
  final press = all
      .where(
        (e) =>
            e.actions.contains('press') &&
            (scope == null || e.ancestors.contains(scope.id)),
      )
      .toList();
  final fresh = scope != null
      ? press
      : press.where((e) => !before.contains(e.id)).toList();
  final exact = press
      .where((e) => e.label.toLowerCase() == text.toLowerCase())
      .toList();
  final exactFresh = exact.where(fresh.contains).toList();
  if (exact.isNotEmpty) return exactFresh.isNotEmpty ? exactFresh : exact;
  return fresh.where((e) => holdsAll(e.label, text)).toList();
}
