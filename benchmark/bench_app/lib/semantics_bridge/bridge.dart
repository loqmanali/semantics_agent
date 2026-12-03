// spec: B3.5 generic semantics bridge: snapshot / query / act derived at run time
// from the live semantics tree, acting through SemanticsOwner.performAction.
// No declarations, and no knowledge of any screen or model.
import 'dart:async';

import 'package:flutter/rendering.dart' show RendererBinding;
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';

import 'reader.dart';

/// A step an agent asks to run, resolved to its component, for `allow` to decide.
class AgentAction {
  AgentAction(this.ref, this.kind, this.label, this.action, this.args);
  final String ref, kind, action;
  final String? label;
  final List<Object?> args;
  Map<String, Object?> toJson() => {
    'ref': ref,
    'component': kind,
    if (label != null && label!.isNotEmpty) 'label': label,
    'action': action,
    'args': args,
  };
}

typedef Allow = FutureOr<bool> Function(AgentAction action);

class _Failure implements Exception {
  _Failure(this.message);
  final String message;
}

class SemanticsBridge {
  SemanticsBridge({
    this.allow,
    SemanticsOwner? Function()? ownerOf,
    Future<void> Function()? settle,
  }) : _ownerOf = ownerOf ?? _defaultOwner,
       _settle = settle ?? _defaultSettle;

  final Allow? allow;
  final SemanticsOwner? Function() _ownerOf;
  final Future<void> Function() _settle;
  SemanticsHandle? _handle;

  /// Turns semantics on (a no-op if something else already did).
  void start() => _handle ??= SemanticsBinding.instance.ensureSemantics();
  void stop() {
    _handle?.dispose();
    _handle = null;
  }

  static SemanticsOwner? _defaultOwner() =>
      RendererBinding.instance.renderViews.firstOrNull?.owner?.semanticsOwner;

  // Waits for frames until nothing animates. If frames stop coming (a hidden
  // window), gives up after 3 s instead of waiting for ever.
  static Future<void> _defaultSettle() async {
    var quiet = 0, stalled = 0;
    for (var i = 0; i < 80 && quiet < 2 && stalled < 3; i++) {
      SchedulerBinding.instance.scheduleFrame();
      var framed = true;
      await SchedulerBinding.instance.endOfFrame.timeout(
        const Duration(seconds: 1),
        onTimeout: () => framed = false,
      );
      stalled = framed ? 0 : stalled + 1;
      quiet = SchedulerBinding.instance.transientCallbackCount == 0
          ? quiet + 1
          : 0;
    }
  }

  List<Entry> read() {
    final root = _ownerOf()?.rootSemanticsNode;
    return root == null ? const [] : readTree(root);
  }

  // ---- snapshot / query ----

  Future<List<Map<String, Object?>>> snapshot() async {
    await _settle();
    return [for (final e in read()) e.toJson()];
  }

  bool _words(String hay, String needle) =>
      RegExp(r'(^|\W)' + RegExp.escape(needle.toLowerCase()) + r'(\W|$)')
          .hasMatch(hay.toLowerCase());

  Future<Map<String, Object?>> query(Map<String, Object?> input) async {
    await _settle();
    var found = read();
    if (input['within'] case final String w) {
      found = found
          .where(
            (e) => e.section.any((s) => s.toLowerCase() == w.toLowerCase()),
          )
          .toList();
    }
    if (input['kind'] case final String k) {
      found = found.where((e) => e.kind == k).toList();
    }
    if (input['text'] case final String t) {
      found = found
          .where(
            (e) => [
              e.label,
              ...e.extra,
              ...e.row,
              ...e.section,
              e.value ?? '',
              ...e.text,
            ].any((x) => _words(x, t)),
          )
          .toList();
    }
    final from = (input['from'] as int?) ?? 0;
    final page = found.skip(from).take(50).toList();
    return {
      'components': [for (final e in page) e.toJson()],
      if (found.length - from - page.length > 0)
        'more': found.length - from - page.length,
    };
  }

  // ---- act ----

  Future<Object?> _queue = Future.value();
  Future<Map<String, Object?>> act(Map<String, Object?> input) {
    final next = _queue.then((_) => _act(input));
    _queue = next.then<Object?>((_) => null, onError: (_) => null);
    return next;
  }

  bool _canDo(Entry e, String action) => switch (action) {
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

  String _name(Entry e) => [
    if (e.section.isNotEmpty) '${e.section.join(' > ')} > ',
    e.label.isEmpty ? e.row.join(' | ') : e.label,
  ].join();

  /// Entries matching [ref]: by ref, by path ("Section > Label"), label, row text, or kind.
  List<Entry> _match(List<Entry> all, String ref, String action) {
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
      final doable = hit.where((e) => _canDo(e, action)).toList();
      if (doable.isNotEmpty) return doable;
    }
    return const [];
  }

  /// Finds the one entry [ref] names, scrolling lists to build more of them
  /// when it isn't built yet (only what is built exists in the tree).
  Future<Entry> _find(String ref, String action) async {
    var all = read();
    var hit = _match(all, ref, action);
    if (hit.isEmpty) {
      var scrolls = 0;
      for (final dir in ['scrollUp', 'scrollDown']) {
        // scrollUp reveals what is after, scrollDown what is before (Flutter's own words).
        final lists = all
            .where((e) => e.actions.contains(dir))
            .map((e) => e.id)
            .toList();
        for (final id in lists) {
          for (
            var i = 0;
            i < 40 && scrolls < 80 && hit.isEmpty;
            i++, scrolls++
          ) {
            final before = read()
                .where((e) => e.id == id)
                .firstOrNull
                ?.scrollPos;
            _perform(
              id,
              dir == 'scrollUp'
                  ? SemanticsAction.scrollUp
                  : SemanticsAction.scrollDown,
            );
            await _settle();
            all = read();
            hit = _match(all, ref, action);
            final now = all.where((e) => e.id == id).firstOrNull;
            if (now == null ||
                now.scrollPos == before ||
                !now.actions.contains(dir)) {
              break;
            }
          }
        }
        if (hit.isNotEmpty) break;
      }
    }
    if (hit.isEmpty) {
      throw _Failure(
        'No component "$ref" that can $action. On screen: ${[for (final e in all.where((e) => e.kind != 'list')) e.label.isEmpty ? (e.row.isEmpty ? e.kind : e.row.first) : e.label].join(', ')}.',
      );
    }
    if (hit.length > 1) {
      throw _Failure(
        '"$ref" is ambiguous: ${hit.map(_name).join(', ')}. Name it with its section, like "${_name(hit.first)}".',
      );
    }
    return hit.single;
  }

  void _perform(int id, SemanticsAction a, [Object? args]) {
    final owner = _ownerOf();
    if (owner == null) throw _Failure('The app has no semantics tree.');
    owner.performAction(id, a, args);
  }

  /// Presses [text] among what is now shown inside [scope] (an entry), or what
  /// newly appeared since [before].
  Future<void> _pick(String text, Set<int> before, Entry? scope) async {
    final all = read();
    final t = text.toLowerCase();
    var cands = all
        .where((e) => e.actions.contains('press') && e.label.toLowerCase() == t)
        .toList();
    if (scope != null) {
      cands = cands.where((e) => e.ancestors.contains(scope.id)).toList();
    } else {
      final fresh = cands.where((e) => !before.contains(e.id)).toList();
      if (fresh.isNotEmpty) cands = fresh;
    }
    if (cands.isEmpty) {
      throw _Failure(
        'Nothing to press labelled "$text". Shown: ${[for (final e in all.where((e) => e.actions.contains('press'))) e.label.isEmpty ? e.kind : e.label].join(', ')}.',
      );
    }
    if (cands.length > 1) {
      throw _Failure('"$text" is ambiguous: ${cands.map(_name).join(', ')}.');
    }
    _perform(cands.single.id, SemanticsAction.tap);
    await _settle();
  }

  Future<Map<String, Object?>> _act(Map<String, Object?> input) async {
    final steps = (input['steps'] as List?) ?? const [];
    final report = <Map<String, Object?>>[];
    for (var i = 0; i < steps.length; i++) {
      try {
        await _settle();
        final step = (steps[i] as Map).cast<String, Object?>();
        final action = '${step['action']}';
        final args = ((step['args'] as List?) ?? const []).cast<Object?>();
        final e = await _find('${step['ref']}', action);
        if (allow != null &&
            !await allow!(AgentAction(e.ref, e.kind, e.label, action, args))) {
          throw _Failure('The app refused $action on ${e.ref}.');
        }
        final before = {for (final x in read()) x.id: jsonKey(x)};
        final changed = await _run(e, action, args);
        await _settle();
        final after = read();
        report.add({
          'ref': e.ref,
          'action': action,
          'changed': ?changed,
          'diff': _diff(before, after),
        });
      } on _Failure catch (f) {
        return {
          'ok': false,
          'error': {'step': i, 'message': f.message},
          'steps': report,
          'values': _values(),
        };
      }
    }
    return {'ok': true, 'steps': report, 'values': _values()};
  }

  static String jsonKey(Entry e) =>
      '${e.kind}|${e.label}|${e.value}|${e.state}|${e.row}';

  /// What changed on screen: entries whose value or state moved, and how many
  /// came or went.
  List<String> _diff(Map<int, String> before, List<Entry> after) {
    final out = <String>[];
    final ids = <int>{};
    var added = 0;
    for (final e in after) {
      ids.add(e.id);
      final was = before[e.id];
      if (was == null) {
        added++;
      } else if (was != jsonKey(e)) {
        out.add('${e.label.isEmpty ? e.kind : e.label}: ${_show(e)}');
      }
    }
    final gone = before.keys.where((id) => !ids.contains(id)).length;
    if (added > 0) out.add('$added appeared');
    if (gone > 0) out.add('$gone went');
    return out.take(8).toList();
  }

  String _show(Entry e) =>
      e.value ??
      (e.state['on'] ?? e.state['checked'] ?? e.state['selected'] ?? '')
          .toString();

  /// Every field's state after a call.
  List<String> _values() => [
    for (final e in read().where(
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
      '${e.section.isEmpty ? '' : '${e.section.join(' > ')} > '}${e.label.isEmpty ? e.kind : e.label}: ${_show(e)}',
  ];

  Future<Object?> _run(Entry e, String action, List<Object?> args) async {
    final arg = args.firstOrNull;
    switch (action) {
      case 'setValue' || 'clear':
        final v = action == 'clear' ? '' : '$arg';
        if (e.kind == 'textField') {
          // A text field offers setText only while it has focus.
          if (!e.can(SemanticsAction.setText)) {
            _perform(e.id, SemanticsAction.focus);
            await _settle();
          }
          _perform(e.id, SemanticsAction.setText, v);
          await _settle();
          final now = read().where((x) => x.id == e.id).firstOrNull;
          if (now != null && (now.value ?? '') != v) {
            throw _Failure(
              'The field kept "${now.value}": the change did not take.',
            );
          }
          return v;
        }
        // A read-only field that expands: open it, then pick the option shown.
        final before = {for (final x in read()) x.id};
        // (a field that is already open is closed first, then opened again)
        if (e.state['open'] == true) {
          _perform(e.id, SemanticsAction.collapse);
          await _settle();
        }
        _perform(
          e.id,
          e.can(SemanticsAction.expand)
              ? SemanticsAction.expand
              : SemanticsAction.tap,
        );
        await _settle();
        await _pick(v, before, null);
        return v;
      case 'setChecked':
        if (arg is! bool) throw _Failure('setChecked takes true or false.');
        final key = e.kind == 'switch' ? 'on' : 'checked';
        if (e.state[key] != arg) {
          _perform(e.id, SemanticsAction.tap);
          await _settle();
          final now = read().where((x) => x.id == e.id).firstOrNull;
          if (now != null && now.state[key] != arg) {
            throw _Failure(
              'It stayed ${now.state[key]}: the change did not take.',
            );
          }
        }
        return arg;
      case 'press':
        final before = {for (final x in read()) x.id};
        if (e.kind == 'dialog' || e.kind == 'menu') {
          if (arg == null) throw _Failure('Press which button? Give its text.');
          await _pick('$arg', before, e);
          return arg;
        }
        _perform(e.id, SemanticsAction.tap);
        await _settle();
        if (arg != null) await _pick('$arg', before, null);
        return arg;
      case 'increase' || 'decrease' || 'dismiss' || 'scrollUp' || 'scrollDown':
        _perform(
          e.id,
          SemanticsAction.values.firstWhere((a) => a.name == action),
        );
        return null;
      case 'expect':
        final have =
            '${e.value ?? e.state['on'] ?? e.state['checked'] ?? e.state['selected'] ?? e.row.join(' | ')}';
        if (have.toLowerCase() != '$arg'.toLowerCase() &&
            !e.row.any((l) => l.toLowerCase() == '$arg'.toLowerCase())) {
          throw _Failure('Expected $arg but it is $have.');
        }
        return null;
    }
    throw _Failure('No action "$action". Actions: ${e.actions}.');
  }
}
