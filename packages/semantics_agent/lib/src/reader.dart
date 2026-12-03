// spec: P1.3 generic reader: the live semantics tree as a flat list of entries.
// Knows nothing about any screen: role comes from flags, section from headings,
// tab panels, route scopes and the visual row.
import 'dart:ui' show CheckedState, Rect, Tristate;

import 'package:flutter/semantics.dart';
import 'package:flutter/rendering.dart' show Matrix4, MatrixUtils;

class Entry {
  Entry({required this.id, required this.kind});
  final int id;
  String kind;
  String label = '';
  List<String> extra = const []; // label lines after the first
  List<String> row = const []; // text on the same visual row
  List<String> section = const [];
  List<String> prefix = const []; // route / tab panel the entry is in
  String? value;
  final state = <String, Object>{};
  List<String> actions = const [];
  int bits = 0; // raw SemanticsAction bits
  Rect rect = Rect.zero;
  Set<int> ancestors = {};
  int? total; // scrollChildren
  double? scrollPos, scrollMax;
  List<String> text = const []; // a dialog's or menu's own text
  int? view; // set only when the app has several views

  String get ref => 'n$id';
  bool can(SemanticsAction a) => (bits & a.index) != 0;
  String get path => [...section, label].where((s) => s.isNotEmpty).join(' > ');

  Map<String, Object?> toJson() => {
    'ref': ref,
    'view': ?view,
    'kind': kind,
    if (label.isNotEmpty) 'label': label,
    if (extra.isNotEmpty) 'detail': extra.join(' | '),
    if (row.isNotEmpty) 'row': row.join(' | '),
    if (section.isNotEmpty) 'section': section.join(' > '),
    if (value != null && value!.isNotEmpty) 'value': value,
    ...state,
    'total': ?total,
    if (text.isNotEmpty) 'text': text,
    'actions': actions,
  };
}

const _interesting = [
  SemanticsAction.tap,
  SemanticsAction.longPress,
  SemanticsAction.setText,
  SemanticsAction.increase,
  SemanticsAction.decrease,
  SemanticsAction.dismiss,
  SemanticsAction.expand,
  SemanticsAction.collapse,
];

class _Ctx {
  _Ctx(this.section, this.scope);
  final List<String> section; // fixed prefix (route / tab panel)
  final int? scope; // dialog/menu entry id, if inside one
}

/// Reads [root] (the semantics tree) into entries, in reading order.
List<Entry> readTree(SemanticsNode root) {
  final out = <Entry>[];
  final texts = <Entry>[];
  final tabs = <Entry>[]; // of the last tab bar seen

  void walk(
    SemanticsNode n,
    Matrix4 parentT,
    List<int> anc,
    _Ctx ctx,
    SemanticsRole parentRole,
  ) {
    if (n.isMergedIntoParent) return;
    final d = n.getSemanticsData();
    final f = d.flagsCollection;
    if (f.isHidden) return;
    final t = n.transform == null ? parentT : parentT.multiplied(n.transform!);
    final rect = MatrixUtils.transformRect(t, d.rect);
    var label = d.label.trim();
    if (label.isEmpty) label = d.tooltip.trim();
    final lines = label
        .split('\n')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final role = d.role;

    var childCtx = ctx;
    Entry? made;

    Entry make(String kind) {
      final e = Entry(id: n.id, kind: kind)
        ..label = lines.isEmpty ? '' : lines.first
        ..extra = lines.length > 1 ? lines.sublist(1) : const []
        ..value = d.value.isEmpty ? null : d.value
        ..bits = d.actions
        ..rect = rect
        ..ancestors = {...anc}
        ..prefix = ctx.section;
      return e;
    }

    final actionable = _interesting.any(d.hasAction);
    if (role == SemanticsRole.tabPanel) {
      // The panel is named by the tab that is selected.
      final sel = tabs.where((e) => e.state['selected'] == true).firstOrNull;
      childCtx = _Ctx([if (sel != null) sel.label], ctx.scope);
    } else if (f.scopesRoute && _modal(n) != null) {
      // A modal route (dialog, menu): its own section, apart from the page below.
      final m = _modal(n)!;
      made = make(m.kind)
        ..label = lines.isNotEmpty ? lines.first : m.name
        ..prefix = const []
        ..actions = ['press'];
      out.add(made);
      childCtx = _Ctx([made.label], n.id);
    } else if (d.hasAction(SemanticsAction.scrollUp) ||
        d.hasAction(SemanticsAction.scrollDown)) {
      made = make('list')
        ..label = ''
        ..value = null
        ..total = d.scrollChildCount
        ..scrollPos = d.scrollPosition
        ..scrollMax = d.scrollExtentMax
        ..actions = [
          if (d.hasAction(SemanticsAction.scrollUp)) 'scrollUp',
          if (d.hasAction(SemanticsAction.scrollDown)) 'scrollDown',
        ];
      if (d.scrollPosition != null && d.scrollExtentMax != null) {
        made.state['scroll'] =
            '${d.scrollPosition!.round()}/${d.scrollExtentMax!.round()}';
      }
      out.add(made);
    } else if (f.isTextField) {
      final readOnly = f.isReadOnly;
      final combo =
          readOnly &&
          (d.hasAction(SemanticsAction.expand) ||
              d.hasAction(SemanticsAction.collapse));
      made = make(combo ? 'combobox' : 'textField');
      if (readOnly && !combo) made.state['readOnly'] = true;
      if (f.isObscured) made.state['obscured'] = true;
      if (combo) made.state['open'] = f.isExpanded == Tristate.isTrue;
      if (f.isFocused == Tristate.isTrue) made.state['focused'] = true;
      made.actions = [
        if (!readOnly) ...[
          'setValue',
          'clear',
        ] else if (combo) ...[
          'setValue',
          'press',
        ],
      ];
      if (f.isEnabled == Tristate.isFalse) made.actions = [];
      out.add(made);
    } else if (f.isToggled != Tristate.none) {
      made = make('switch')..state['on'] = f.isToggled == Tristate.isTrue;
      made.actions = ['setChecked', 'press'];
      out.add(made);
    } else if (f.isChecked != CheckedState.none) {
      final radio = f.isInMutuallyExclusiveGroup;
      made = make(radio ? 'radio' : 'checkbox')
        ..state['checked'] = f.isChecked == CheckedState.isTrue
            ? true
            : f.isChecked == CheckedState.isFalse
            ? false
            : 'mixed';
      made.actions = radio ? ['press'] : ['setChecked', 'press'];
      out.add(made);
    } else if (role == SemanticsRole.tab) {
      made = make('tab')..state['selected'] = f.isSelected == Tristate.isTrue;
      made.actions = ['press'];
      tabs.add(made);
      out.add(made);
    } else if (f.isSlider) {
      made = make('slider')
        ..actions = [
          if (d.hasAction(SemanticsAction.increase)) 'increase',
          if (d.hasAction(SemanticsAction.decrease)) 'decrease',
        ];
      out.add(made);
    } else if (f.isHeader && lines.isNotEmpty) {
      made = make('header')..actions = const [];
      out.add(made);
      texts.add(made);
    } else if (actionable) {
      final kind = f.isLink
          ? 'link'
          : role == SemanticsRole.menuItem
          ? 'menuitem'
          : 'button';
      made = make(kind)
        ..actions = [
          'press',
          if (d.hasAction(SemanticsAction.dismiss)) 'dismiss',
        ];
      out.add(made);
    } else if (lines.isNotEmpty) {
      made = make('text')..actions = const [];
      out.add(made);
      texts.add(made);
    }
    if (made != null &&
        f.isEnabled == Tristate.isFalse &&
        made.kind != 'textField') {
      made.state['disabled'] = true;
      made.actions = const [];
    }
    if (made != null &&
        f.isEnabled == Tristate.isFalse &&
        made.kind == 'textField') {
      made.state['disabled'] = true;
    }
    // spec: P5.2 any node with a selected state reports it, true or false.
    // Switches and checkboxes already say on/checked; skip the duplicate.
    if (made != null &&
        f.isSelected != Tristate.none &&
        !made.state.containsKey('on') &&
        !made.state.containsKey('checked')) {
      made.state['selected'] = f.isSelected == Tristate.isTrue;
    }
    if (role == SemanticsRole.tabBar) tabs.clear();

    final nextAnc = [...anc, n.id];
    for (final c in n.debugListChildrenInOrder(
      DebugSemanticsDumpOrder.traversalOrder,
    )) {
      walk(
        c,
        t,
        nextAnc,
        childCtx,
        role == SemanticsRole.none ? parentRole : role,
      );
    }
  }

  walk(
    root,
    Matrix4.identity(),
    const [],
    _Ctx(const [], null),
    SemanticsRole.none,
  );

  // Row pass: a text on the same visual row as an actionable entry is that
  // entry's row text, not a heading.
  bool sameRow(Rect a, Rect b) {
    final top = a.top > b.top ? a.top : b.top;
    final bottom = a.bottom < b.bottom ? a.bottom : b.bottom;
    final h = (a.height < b.height ? a.height : b.height);
    return h > 0 && (bottom - top) >= h * 0.5;
  }

  bool actionableKind(Entry e) =>
      e.kind != 'text' &&
      e.kind != 'header' &&
      e.kind != 'list' &&
      e.kind != 'dialog' &&
      e.kind != 'menu';
  final consumed = <Entry>{};
  for (final tx in texts.where((e) => e.kind == 'text')) {
    // Text inside a dialog/menu is that scope's own text.
    final scopeEntry = out
        .where(
          (e) =>
              (e.kind == 'dialog' || e.kind == 'menu') &&
              tx.ancestors.contains(e.id),
        )
        .firstOrNull;
    if (scopeEntry != null) {
      if (tx.label != scopeEntry.label) {
        scopeEntry.text = [...scopeEntry.text, tx.label];
      }
      consumed.add(tx);
      continue;
    }
    final partners = out
        .where((e) => actionableKind(e) && sameRow(tx.rect, e.rect))
        .toList();
    if (partners.isNotEmpty) {
      for (final p in partners) {
        p.row = [tx.label, ...tx.extra];
      }
      consumed.add(tx);
    }
  }

  // Section pass, in reading order: a remaining header or text is the heading
  // for what follows in the same route or tab panel.
  final result = <Entry>[];
  final markerOf = <String, String?>{};
  for (final e in out) {
    if (consumed.contains(e)) continue;
    final key = e.prefix.join('>');
    if (e.kind == 'header' || e.kind == 'text') {
      markerOf[key] = e.label;
      if (e.kind == 'header') result.add(e..section = [...e.prefix]);
      continue;
    }
    final marker = markerOf[key];
    e.section = e.kind == 'dialog' || e.kind == 'menu'
        ? const []
        : [...e.prefix, ?marker];
    result.add(e);
  }
  return result;
}

/// Whether [n] (a route scope) holds a dialog or a menu, by role, and its name:
/// its own label or the first route-naming label inside it.
({String kind, String name})? _modal(SemanticsNode n) {
  String? kind;
  String name = '';
  void scan(SemanticsNode x) {
    final d = x.getSemanticsData();
    final r = d.role.name;
    kind ??= r == 'menu'
        ? 'menu'
        : (r == 'alertDialog' || r == 'dialog')
        ? 'dialog'
        : null;
    if (name.isEmpty && d.flagsCollection.namesRoute) {
      name = d.label.trim().split('\n').first;
    }
    x.visitChildren((c) {
      scan(c);
      return true;
    });
  }

  scan(n);
  return kind == null ? null : (kind: kind!, name: name);
}
