// spec: P1.4 how a step's ref names a component: by ref, path, label, row
// text or kind, among those that can do the step's action.
import 'reader.dart';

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

/// Entries matching [ref]: by ref, by path ("Section > Label"), label, row text, or kind.
List<Entry> match(List<Entry> all, String ref, String action) {
  final r = ref.trim().toLowerCase();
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
  ];
  for (final t in tiers) {
    final hit = all.where(t).toList();
    final doable = hit.where((e) => canDo(e, action)).toList();
    if (doable.isNotEmpty) return doable;
  }
  return const [];
}
