// spec: B3.3 prototype bridge, throwaway. Declares the screen's components over
// the Settings model (not over widgets), so registering touches no semantics.
// Mirrors an earlier in-house snapshot / query / act tool set.
import 'dart:async';

import '../settings.dart';

/// A step an agent asks to run, resolved to its component, for `allow` to decide.
class AgentAction {
  AgentAction(
    this.ref,
    this.component,
    this.label,
    this.action,
    this.args,
    this.confirm,
  );
  final String ref, component, action;
  final String? label, confirm;
  final List<Object?> args;
  Map<String, Object?> toJson() => {
    'ref': ref,
    'component': component,
    if (label != null) 'label': label,
    'action': action,
    'args': args,
    if (confirm != null) 'confirm': confirm,
  };
}

typedef Allow = FutureOr<bool> Function(AgentAction action);

class _Failure implements Exception {
  _Failure(this.message);
  final String message;
}

class Bridge {
  Bridge(this.settings, {this.allow});
  final Settings settings;

  /// spec: B3.3 app-level `allow`; null means components with a `confirm`
  /// fail with "Needs a person".
  final Allow? allow;

  // Fixed refs for the fixed components, member menus by original position.
  static const _switchRefs = {
    'email:deploy-failures': 'c3',
    'email:weekly-digest': 'c4',
    'email:mentions': 'c5',
    'slack:deploy-failures': 'c6',
    'slack:new-members': 'c7',
  };
  static const _labels = {
    'deploy-failures': 'Deploy failures',
    'weekly-digest': 'Weekly digest',
    'mentions': 'Mentions',
    'new-members': 'New members',
  };
  static const _visibleMenus = 5;

  Map<String, Object?> _menu(Member m) => {
    'ref': 'c${10 + memberNames.indexOf(m.name)}',
    'kind': 'menu',
    'row': m.name,
    'section': 'Members',
    'value': m.role,
    'items': [m.admin ? 'Make member' : 'Make admin', 'Remove'],
    'actions': ['press'],
  };

  /// Every component, wherever it is (tabs need no switching: the state is the
  /// model's). Order: General, Members, Notifications, Save, dialog.
  List<Map<String, Object?>> components() => [
    {
      'ref': 'c1',
      'kind': 'input',
      'label': 'Project name',
      'section': 'General',
      'value': settings.name,
      'actions': ['setValue', 'clear'],
    },
    {
      'ref': 'c2',
      'kind': 'select',
      'label': 'Visibility',
      'section': 'General',
      'value': settings.visibility.name,
      // spec: B3.3 options listed even though the dropdown is closed.
      'items': [
        for (final v in Visibility.values)
          {'value': v.name, 'label': _title(v.name)},
      ],
      'actions': ['setValue'],
    },
    for (final m in settings.members) _menu(m),
    for (final (sec, map) in [
      ('Email', settings.email),
      ('Slack', settings.slack),
    ])
      for (final e in map.entries)
        {
          'ref': _switchRefs['${sec.toLowerCase()}:${e.key}']!,
          'kind': 'switch',
          'label': _labels[e.key],
          'section': 'Notifications > $sec',
          'checked': e.value,
          'actions': ['setChecked'],
        },
    {
      'ref': 'c8',
      'kind': 'button',
      'label': 'Save',
      'actions': ['press'],
    },
    if (settings.pendingRemoval case final m?)
      {
        'ref': 'c9',
        'kind': 'dialog',
        'text': [
          'Remove ${m.name}?',
          '${m.name} will lose access to this project.',
        ],
        'buttons': ['Cancel', 'Remove'],
        'confirm': _confirmText(m),
        'actions': ['press'],
      },
  ];

  static String _title(String s) => s[0].toUpperCase() + s.substring(1);
  static String _confirmText(Member m) => 'Remove ${m.name} from the project';

  /// The tool `snapshot`: the screen's components; long member lists are cut.
  List<Map<String, Object?>> snapshot() {
    var menus = 0, hidden = 0;
    final out = <Map<String, Object?>>[];
    for (final c in components()) {
      if (c['kind'] == 'menu' && ++menus > _visibleMenus) {
        hidden++;
        continue;
      }
      out.add(c);
    }
    if (hidden > 0) {
      out.add({
        'more': hidden,
        'hint': 'member menus left out: query with text finds one, closed: true lists all',
      });
    }
    return out;
  }

  bool _words(String hay, String needle) =>
      RegExp(r'(^|\W)' + RegExp.escape(needle.toLowerCase()) + r'(\W|$)')
          .hasMatch(hay.toLowerCase());

  /// The tool `query`: finds components by text without listing the screen.
  Map<String, Object?> query(Map<String, Object?> input) {
    var found = components();
    if (input['within'] case final String w) {
      if (w.toLowerCase() != 'members') {
        return {'error': 'No list "$w". Lists: Members.'};
      }
      final from = (input['from'] as int?) ?? 0;
      final rows = [
        for (final m in settings.members.skip(from).take(50))
          {'value': m.id, 'label': m.name, 'role': m.role},
      ];
      return {
        'items': rows,
        'more': (settings.members.length - from - rows.length).clamp(0, 999),
      };
    }
    if (input['kind'] case final String k) {
      found = found.where((c) => c['kind'] == k).toList();
    }
    if (input['text'] case final String t) {
      found = found
          .where(
            (c) => [
              c['label'],
              c['row'],
              c['section'],
            ].any((x) => x is String && _words(x, t)),
          )
          .toList();
    } else if (input['closed'] != true && input['kind'] == null) {
      return {'components': snapshot()};
    }
    return {'components': found};
  }

  // One act at a time, in order, so a pending allow can't be answered by the agent.
  Future<Object?> _queue = Future.value();
  Future<Map<String, Object?>> act(Map<String, Object?> input) {
    final next = _queue.then((_) => _act(input));
    _queue = next.then<Object?>((_) => null, onError: (_) => null);
    return next;
  }

  Map<String, Object?> _resolve(String ref) {
    final all = components();
    final r = ref.trim().toLowerCase();
    bool path(Map<String, Object?> c) {
      final label = c['label'] as String?;
      if (label == null) return false;
      final full = '${c['section'] ?? ''} > $label'.toLowerCase();
      return full == r || full.endsWith(' > $r');
    }

    final tiers = <bool Function(Map<String, Object?>)>[
      (c) => (c['ref'] as String).toLowerCase() == r,
      path,
      (c) => (c['label'] as String?)?.toLowerCase() == r,
      (c) => (c['row'] as String?)?.toLowerCase() == r,
      (c) => c['kind'] == r,
    ];
    for (final t in tiers) {
      final hit = all.where(t).toList();
      if (hit.length == 1) return hit.single;
      if (hit.length > 1) {
        throw _Failure(
          '"$ref" is ambiguous: ${[for (final c in hit) '${c['section'] != null ? '${c['section']} > ' : ''}${c['label'] ?? c['row']}'].join(', ')}. Name it with its section, like "Notifications > Email > ${hit.first['label']}".',
        );
      }
    }
    throw _Failure(
      'No component "$ref". On screen: ${[for (final c in all.where((c) => c['kind'] != 'menu')) c['label'] ?? c['kind']].join(', ')}, and a menu per member by name.',
    );
  }

  Future<Map<String, Object?>> _act(Map<String, Object?> input) async {
    final steps = (input['steps'] as List?) ?? const [];
    final report = <Map<String, Object?>>[];
    for (var i = 0; i < steps.length; i++) {
      try {
        final step = (steps[i] as Map).cast<String, Object?>();
        final c = _resolve('${step['ref']}');
        final action = '${step['action']}';
        final args = ((step['args'] as List?) ?? const []).cast<Object?>();
        if (!(c['actions'] as List).contains(action) && action != 'expect') {
          throw _Failure(
            '${c['label'] ?? c['row'] ?? c['kind']} takes ${c['actions']}, not $action.',
          );
        }
        final confirm = _confirmFor(c, action, args);
        if (confirm != null && allow == null) {
          throw _Failure(
            'Needs a person: "$confirm". Ask them to do it themselves.',
          );
        }
        if (allow != null &&
            !await allow!(
              AgentAction(
                c['ref'] as String,
                c['kind'] as String,
                c['label'] as String?,
                action,
                args,
                confirm,
              ),
            )) {
          throw _Failure(
            confirm != null
                ? 'The person said no to "$confirm".'
                : 'The app refused $action on ${c['ref']}.',
          );
        }
        final changed = _run(c, action, args);
        report.add({'ref': c['ref'], 'action': action, 'changed': ?changed});
      } on _Failure catch (e) {
        return {
          'ok': false,
          'error': {'step': i, 'message': e.message},
          'steps': report,
          'values': _values(),
        };
      }
    }
    return {'ok': true, 'steps': report, 'values': _values()};
  }

  String? _confirmFor(
    Map<String, Object?> c,
    String action,
    List<Object?> args,
  ) =>
      c['kind'] == 'dialog' &&
          action == 'press' &&
          '${args.firstOrNull}'.toLowerCase() == 'remove'
      ? c['confirm'] as String
      : null;

  Never _canceled() => throw _Failure('The app canceled the change.');

  Object? _run(Map<String, Object?> c, String action, List<Object?> args) {
    final a = ChangeSource.agent;
    final arg = args.firstOrNull;
    final ref = c['ref'] as String;
    switch ((c['kind'], action)) {
      case ('input', 'setValue' || 'clear'):
        final v = action == 'clear' ? '' : '$arg';
        if (!settings.setName(v, source: a)) _canceled();
        return v;
      case ('select', 'setValue'):
        final v = Visibility.values
            .where((v) => v.name == '$arg'.toLowerCase())
            .firstOrNull;
        if (v == null) {
          throw _Failure('"$arg" isn\'t an option: private, internal, public.');
        }
        if (!settings.setVisibility(v, source: a)) _canceled();
        return v.name;
      case ('switch', 'setChecked'):
        if (arg is! bool) throw _Failure('setChecked takes true or false.');
        final entry = _switchRefs.entries
            .firstWhere((e) => e.value == ref)
            .key
            .split(':');
        final map = entry[0] == 'email' ? settings.email : settings.slack;
        if (!settings.setSwitch(map, entry[1], arg, source: a)) _canceled();
        return arg;
      case ('menu', 'press'):
        final m = settings.members.firstWhere((m) => m.name == c['row']);
        final item = '$arg'.toLowerCase();
        if (item == 'remove') {
          settings.requestRemoval(
            m,
          ); // opens the real dialog; a person must confirm
          return 'asked to remove ${m.name}';
        }
        if (item == 'make admin' || item == 'make member') {
          if (item == (m.admin ? 'make member' : 'make admin')) {
            if (!settings.toggleAdmin(m, source: a)) _canceled();
            return m.role;
          }
        }
        throw _Failure('${m.name}\'s menu has ${c['items']}.');
      case ('button', 'press'):
        settings.save();
        return 'saved (${settings.saves.length})';
      case ('dialog', 'press'):
        final b = '$arg'.toLowerCase();
        if (b != 'cancel' && b != 'remove') {
          throw _Failure('The dialog has Cancel and Remove.');
        }
        final m = settings.pendingRemoval;
        if (!settings.resolveRemoval(b == 'remove', source: a)) _canceled();
        return b == 'remove' ? 'removed ${m?.name}' : 'canceled';
      case (_, 'expect'):
        final have = c['value'] ?? c['checked'] ?? c['row'];
        if ('$have'.toLowerCase() != '$arg'.toLowerCase()) {
          throw _Failure('Expected $arg but it is $have.');
        }
        return null;
    }
    throw _Failure('Can\'t $action that.');
  }

  /// Every field's value after a call (the settings the task is about).
  Map<String, Object?> _values() => {
    'Project name': settings.name,
    'Visibility': settings.visibility.name,
    'members': settings.members.length,
    'admins': [
      for (final m in settings.members)
        if (m.admin) m.name,
    ],
    'Email': Map.of(settings.email),
    'Slack': Map.of(settings.slack),
    if (settings.pendingRemoval case final m?) 'dialog': _confirmText(m),
    'saves': settings.saves.length,
  };
}
