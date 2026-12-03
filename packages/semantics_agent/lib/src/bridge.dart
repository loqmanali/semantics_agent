// spec: P1.3, P1.4, P1.5 generic bridge: snapshot / query / act derived at run time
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
    Iterable<(int, SemanticsOwner)> Function()? owners,
    Future<void> Function()? settle,
  }) : _owners = owners ?? _defaultOwners,
       _settle = settle ?? _defaultSettle;

  final Allow? allow;
  final Iterable<(int, SemanticsOwner)> Function() _owners; // (view id, owner)
  final _ownerOfId = <int, SemanticsOwner>{}; // filled by read()
  final Future<void> Function() _settle;
  SemanticsHandle? _handle;

  /// Turns semantics on (a no-op if something else already did).
  void start() => _handle ??= SemanticsBinding.instance.ensureSemantics();
  void stop() {
    _handle?.dispose();
    _handle = null;
  }

  // Every render view, not only the first (rootPipelineOwner has no owner).
  static Iterable<(int, SemanticsOwner)> _defaultOwners() => [
    for (final v in RendererBinding.instance.renderViews)
      if (v.owner?.semanticsOwner case final o?) (v.flutterView.viewId, o),
  ];

  // Waits for frames until nothing animates. If frames stop coming (a hidden
  // window), gives up after 3 s instead of waiting for ever. While frames are
  // disabled (a hidden window) scheduleFrame() does nothing, so a forced frame
  // is asked for instead. spec: P8.1
  static Future<void> _defaultSettle() async {
    var quiet = 0, stalled = 0;
    for (var i = 0; i < 80 && quiet < 2 && stalled < 3; i++) {
      final scheduler = SchedulerBinding.instance;
      scheduler.framesEnabled
          ? scheduler.scheduleFrame()
          : scheduler.scheduleForcedFrame();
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

  /// Entries of every view, listed by view; each carries its view id only
  /// when there is more than one view.
  List<Entry> read() {
    final views = _owners().toList()..sort((a, b) => a.$1.compareTo(b.$1));
    _ownerOfId.clear();
    final out = <Entry>[];
    for (final (id, owner) in views) {
      final root = owner.rootSemanticsNode;
      if (root == null) continue;
      for (final e in readTree(root)) {
        if (views.length > 1) e.view = id;
        _ownerOfId[e.id] = owner;
        out.add(e);
      }
    }
    return out;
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
    if (e.view != null) 'view ${e.view}: ',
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
    final owner = _ownerOfId[id];
    if (owner == null) throw _Failure('That component is no longer on screen.');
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
        // spec: P5.3 an obscured field's text is not shown to `allow` either.
        final shown = e.state['obscured'] == true
            ? [for (final a in args) _hidden('$a'.length)]
            : args;
        if (allow != null &&
            !await allow!(AgentAction(e.ref, e.kind, e.label, action, shown))) {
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

  // spec: P5.3 the one form an obscured field's text takes outside the app.
  static String _hidden(int length) => '(hidden, $length characters)';

  String _show(Entry e) => e.state['obscured'] == true
      ? _hidden((e.value ?? '').length)
      : e.value ??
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
          // spec: P5.1 an obscured field reads back masked: compare lengths,
          // and skip the check when nothing readable came back.
          final hide = e.state['obscured'] == true;
          final got = now?.value ?? '';
          if (now != null &&
              (hide ? got.isNotEmpty && got.length != v.length : got != v)) {
            throw _Failure(
              hide
                  ? 'The field did not keep the text: the change did not take.'
                  : 'The field kept "$got": the change did not take.',
            );
          }
          return hide ? _hidden(v.length) : v;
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
        if (e.state['obscured'] == true) {
          throw _Failure('A hidden field cannot be checked.'); // spec: P5.3
        }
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
