// spec: B1.3, B1.4, B1.6, B1.7
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

const String saveLogPath = String.fromEnvironment('BENCH_SAVE_LOG');

const memberNames = [
  'Ada Okafor', 'Ben Carter', 'Chloé Martin', 'Daniel Kim', 'Elena Rossi',
  'Farah Haddad', 'Gabriel Silva', 'Hana Sato', 'Ivan Petrov', 'Julia Novak',
  'Kofi Mensah', 'Lena Fischer', 'Mateo García', 'Nadia Ali', 'Oscar Lindqvist',
  'Priya Shah', 'Quinn Murphy', 'Rafael Costa', 'Sofia Andersson',
  'Tom Becker', 'Uma Iyer', 'Victor Dubois', 'Wen Li', 'Yusuf Demir', //
];

/// spec: B1.4 lowercase, every run of non a-z becomes `-`.
String memberId(String name) =>
    name.toLowerCase().replaceAll(RegExp(r'[^a-z]+'), '-');

class Member {
  Member(this.name, {this.admin = false});
  final String name;
  bool admin;
  String get id => memberId(name);
  String get role => admin ? 'admin' : 'member';
  Map<String, Object> toJson() => {'id': id, 'name': name, 'role': role};
}

enum Visibility { private, internal, public }

// spec: B3.3 who made a change; the change path can cancel it.
enum ChangeSource { user, agent }

class ChangeDetails {
  ChangeDetails(this.source);
  final ChangeSource source;
  bool canceled = false;
  void cancel() => canceled = true;
}

/// Called before a change is applied: `key` is `name`, `visibility`,
/// `role:<id>`, `email:<key>`, `slack:<key>` or `remove:<id>`.
typedef ChangeGuard = void Function(
  String key,
  Object? value,
  ChangeDetails details,
);

class Settings extends ChangeNotifier {
  String name = 'Apollo';
  Visibility visibility = Visibility.private;
  final members = [
    for (final n in memberNames) Member(n, admin: n == 'Ada Okafor'),
  ];
  // spec: B1.6 section -> switch key -> value, insertion ordered.
  final email = {
    'deploy-failures': false,
    'weekly-digest': true,
    'mentions': true,
  };
  final slack = {'deploy-failures': true, 'new-members': false};

  /// spec: B1.7 in-memory saves (always kept; also appended to the log file).
  final saves = <Map<String, Object?>>[];

  /// spec: B3.3 app-level hook; null in every arm except the bridge.
  ChangeGuard? guard;

  /// The member whose removal awaits the dialog's answer (B1.5).
  Member? pendingRemoval;

  bool _change(
    String key,
    Object? value,
    ChangeSource source,
    void Function() apply,
  ) {
    final details = ChangeDetails(source);
    guard?.call(key, value, details);
    if (details.canceled) return false;
    apply();
    notifyListeners();
    return true;
  }

  bool setName(String v, {ChangeSource source = ChangeSource.user}) =>
      name == v || _change('name', v, source, () => name = v);

  bool setVisibility(Visibility v, {ChangeSource source = ChangeSource.user}) =>
      _change('visibility', v.name, source, () => visibility = v);

  bool setSwitch(
    Map<String, bool> section,
    String key,
    bool v, {
    ChangeSource source = ChangeSource.user,
  }) {
    final tag = identical(section, email) ? 'email' : 'slack';
    return _change('$tag:$key', v, source, () => section[key] = v);
  }

  bool toggleAdmin(Member m, {ChangeSource source = ChangeSource.user}) =>
      _change(
        'role:${m.id}',
        m.admin ? 'member' : 'admin',
        source,
        () => m.admin = !m.admin,
      );

  /// Opens the confirmation (B1.5); the member goes only on [resolveRemoval].
  void requestRemoval(Member m) {
    pendingRemoval = m;
    notifyListeners();
  }

  bool resolveRemoval(bool ok, {ChangeSource source = ChangeSource.user}) {
    final m = pendingRemoval;
    if (m == null) return false;
    pendingRemoval = null;
    if (!ok) {
      notifyListeners();
      return true;
    }
    final done = _change(
      'remove:${m.id}',
      null,
      source,
      () => members.remove(m),
    );
    if (!done) notifyListeners();
    return done;
  }

  Map<String, Object?> toJson() => {
    'name': name,
    'visibility': visibility.name,
    'members': [for (final m in members) m.toJson()],
    'email': Map.of(email),
    'slack': Map.of(slack),
  };

  void save() {
    final json = toJson();
    saves.add(json);
    if (saveLogPath.isNotEmpty) {
      File(saveLogPath)
          .writeAsStringSync('${jsonEncode(json)}\n', mode: FileMode.append);
    }
  }
}
