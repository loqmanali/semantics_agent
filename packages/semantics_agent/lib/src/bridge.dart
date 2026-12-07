// spec: P1.3, P1.4, P1.5 generic bridge: snapshot / query / act derived at run time
// from the live semantics tree, acting through SemanticsOwner.performAction.
// No declarations, and no knowledge of any screen or model.
import 'dart:async';

import 'package:flutter/rendering.dart' show RendererBinding;
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';

import 'match.dart';
import 'reader.dart';
import 'report.dart';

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

  /// spec: P14.1 one line per component.
  Future<String> snapshot() async {
    await _settle();
    return snapshotText(read());
  }

  bool _words(String hay, String needle) =>
      RegExp(r'(^|\W)' + RegExp.escape(needle.toLowerCase()) + r'(\W|$)')
          .hasMatch(hay.toLowerCase());

  Future<String> query(Map<String, Object?> input) async {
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
              // spec: P14.2 an obscured value is not searched: a hit would
              // confirm a guess.
              if (e.state['obscured'] != true) e.value ?? '',
              ...e.text,
            ].any((x) => _words(x, t)),
          )
          .toList();
    }
    return queryText(found, (input['from'] as int?) ?? 0);
  }

  // ---- act ----

  Future<Object?> _queue = Future.value();
  Future<Map<String, Object?>> act(Map<String, Object?> input) {
    final next = _queue.then((_) => _act(input));
    _queue = next.then<Object?>((_) => null, onError: (_) => null);
    return next;
  }

  /// The entries [ref] names (see [match]), scrolling every list on screen
  /// to build more rows until one matches; with how many scrolls it took and
  /// whether it stopped at its limit before the lists' ends (spec: P16.3).
  Future<({List<Entry> hit, List<Entry> all, int scrolls, bool capped})>
  _search(String ref, String action) async {
    var all = read();
    var hit = match(all, ref, action);
    var scrolls = 0, capped = false;
    for (final dir in ['scrollUp', 'scrollDown']) {
      if (hit.isNotEmpty) break;
      // scrollUp reveals what is after, scrollDown what is before (Flutter's own words).
      final lists = all.where((e) => e.actions.contains(dir)).map((e) => e.id);
      for (final id in lists.toList()) {
        for (var i = 0; i < 40 && scrolls < 80 && hit.isEmpty; i++, scrolls++) {
          final before = read().where((e) => e.id == id).firstOrNull?.scrollPos;
          _perform(
            id,
            dir == 'scrollUp'
                ? SemanticsAction.scrollUp
                : SemanticsAction.scrollDown,
          );
          await _settle();
          all = read();
          hit = match(all, ref, action);
          final now = all.where((e) => e.id == id).firstOrNull;
          if (now == null ||
              now.scrollPos == before ||
              !now.actions.contains(dir)) {
            break;
          }
          capped = capped || i == 39 || scrolls == 79;
        }
      }
    }
    return (hit: hit, all: all, scrolls: scrolls, capped: capped);
  }

  /// Finds the one entry [ref] names, scrolling lists to build more of them
  /// when it isn't built yet (only what is built exists in the tree).
  Future<Entry> _find(String ref, String action) async {
    final (:hit, :all, :scrolls, :capped) = await _search(ref, action);
    if (hit.isEmpty) {
      throw _Failure(notFound(ref, action, all, scrolls, capped));
    }
    if (hit.length > 1) {
      throw _Failure(
        '"$ref" is ambiguous: ${hit.map(nameOf).join(', ')}. Name it with its section, like "${nameOf(hit.first)}".',
      );
    }
    return hit.single;
  }

  /// spec: P17.1 passes when nothing matches [ref] after every list on
  /// screen was scrolled to its ends; `allow` is asked, as for expect, with
  /// the ref as written (no component was found).
  Future<void> _gone(String ref) async {
    final (:hit, :all, :scrolls, :capped) = await _search(ref, 'expectGone');
    if (hit.isNotEmpty) throw _Failure(stillThere(ref, hit));
    if (capped) throw _Failure(notProven(ref, scrolls));
    if (allow != null &&
        !await allow!(AgentAction(ref, '', null, 'expectGone', const []))) {
      throw _Failure('The app refused expectGone on $ref.');
    }
  }

  void _perform(int id, SemanticsAction a, [Object? args]) {
    final owner = _ownerOfId[id];
    if (owner == null) throw _Failure('That component is no longer on screen.');
    owner.performAction(id, a, args);
  }

  /// Presses the item [text] names (see [pickable]) and returns its label.
  Future<String> _pick(String text, Set<int> before, Entry? scope) async {
    final all = read();
    final cands = pickable(all, text, before, scope);
    if (cands.isEmpty) {
      throw _Failure(
        'Nothing to press labelled "$text". Shown: ${[for (final e in all.where((e) => e.actions.contains('press'))) e.label.isEmpty ? e.kind : e.label].join(', ')}.',
      );
    }
    if (cands.length > 1) {
      throw _Failure('"$text" is ambiguous: ${cands.map(nameOf).join(', ')}.');
    }
    _perform(cands.single.id, SemanticsAction.tap);
    await _settle();
    return cands.single.label;
  }

  /// spec: P15.3 runs [pick] after [opener] opened a menu, a select or a
  /// dialog; when it fails, closes what it opened (the select collapsed, or
  /// the new menu or its barrier dismissed) so the next call begins on the
  /// page, and says so when nothing closed it.
  Future<T> _closeOnFail<T>(
    Future<T> Function() pick,
    Set<int> before,
    Entry opener,
  ) async {
    try {
      return await pick();
    } on _Failure catch (f) {
      bool isOpen(Entry x) => x.id == opener.id
          ? x.state['open'] == true
          : !before.contains(x.id) && (x.kind == 'menu' || x.kind == 'dialog');
      final now = read();
      final out = now.where(
        (x) => !before.contains(x.id) && x.can(SemanticsAction.dismiss),
      );
      final closer = now.any((x) => x.id == opener.id && isOpen(x))
          ? (opener.id, SemanticsAction.collapse)
          : (out.firstOrNull?.id, SemanticsAction.dismiss);
      if (closer.$1 case final id?) {
        _perform(id, closer.$2);
        await _settle();
      } else if (!now.any(isOpen)) {
        rethrow; // nothing it opened is there
      }
      final what = opener.kind == 'combobox' ? 'list' : 'menu';
      final how = read().any(isOpen) ? 'is still open' : 'was closed';
      throw _Failure('${f.message} The $what $how.'); // spec: P16.3
    }
  }

  Future<Map<String, Object?>> _act(Map<String, Object?> input) async {
    final steps = (input['steps'] as List?) ?? const [];
    final report = <Map<String, Object?>>[];
    Set<String>? start; // spec: P13.1, P15.2 what was on screen at the start
    for (var i = 0; i < steps.length; i++) {
      try {
        await _settle();
        start ??= {for (final x in read()) identity(x)};
        final step = (steps[i] as Map).cast<String, Object?>();
        final action = '${step['action']}';
        final args = ((step['args'] as List?) ?? const []).cast<Object?>();
        if (action == 'expectGone') {
          await _gone('${step['ref']}');
          report.add({'ref': '${step['ref']}', 'action': action, 'diff': []});
          continue;
        }
        final e = await _find('${step['ref']}', action);
        // spec: P5.3 an obscured field's text is not shown to `allow` either.
        final shown = e.state['obscured'] == true
            ? [for (final a in args) hidden('$a'.length)]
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
          'diff': diff(before, after),
        });
      } on _Failure catch (f) {
        return {
          'ok': false,
          'error': {'step': i, 'message': f.message},
          'steps': report,
          'values': values(read()),
          ...appeared(start, read()),
        };
      }
    }
    // spec: P14.3 no values on success: changed, diff and expect say it.
    return {'ok': true, 'steps': report, ...appeared(start, read())};
  }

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
          return hide ? hidden(v.length) : v;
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
        return _closeOnFail(() => _pick(v, before, null), before, e);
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
          return _pick('$arg', before, e);
        }
        _perform(e.id, SemanticsAction.tap);
        await _settle();
        if (arg == null) return null;
        return _closeOnFail(() => _pick('$arg', before, null), before, e);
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
