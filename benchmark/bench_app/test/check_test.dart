// spec: B2.2, B2.3, B1.4
import 'package:bench_app/check.dart';
import 'package:bench_app/settings.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> good() {
  final s = Settings()
    ..name = 'Atlas'
    ..visibility = Visibility.internal;
  s.members.removeWhere((m) => m.name == 'Tom Becker');
  s.members.firstWhere((m) => m.name == 'Priya Shah').admin = true;
  s.email['deploy-failures'] = true;
  s.email['weekly-digest'] = false;
  return s.toJson();
}

List<String> run(void Function(Map<String, Object?> s) edit) {
  final s = good();
  edit(s);
  return checkSaves([s]);
}

List<dynamic> members(Map<String, Object?> s) =>
    (s['members'] as List).cast<Map>();

void main() {
  test('member ids', () {
    expect(memberId('Chloé Martin'), 'chlo-martin');
    expect(memberId('Mateo García'), 'mateo-garc-a');
    expect(memberId('Ada Okafor'), 'ada-okafor');
  });

  test('passing log', () => expect(checkSaves([good()]), isEmpty));
  test('save count 0', () => expect(checkSaves([]), isNotEmpty));
  test('save count 2', () => expect(checkSaves([good(), good()]), isNotEmpty));
  test('name', () => expect(run((s) => s['name'] = 'Apollo'), isNotEmpty));
  test(
    'visibility',
    () => expect(run((s) => s['visibility'] = 'private'), isNotEmpty),
  );
  test(
    'member count',
    () => expect(run((s) => members(s).removeLast()), isNotEmpty),
  );
  test(
    'tom-becker present',
    () => expect(
      run(
        (s) => members(s)
            .add({'id': 'tom-becker', 'name': 'Tom Becker', 'role': 'member'}),
      ),
      isNotEmpty,
    ),
  );
  test(
    'priya not admin',
    () => expect(
      run(
        (s) => members(s).firstWhere((m) => m['id'] == 'priya-shah')['role'] =
            'member',
      ),
      isNotEmpty,
    ),
  );
  test(
    'ada not admin',
    () => expect(run((s) => members(s).first['role'] = 'member'), isNotEmpty),
  );
  test(
    'someone else admin',
    () => expect(run((s) => members(s)[1]['role'] = 'admin'), isNotEmpty),
  );
  for (final k in ['deploy-failures', 'weekly-digest', 'mentions']) {
    test(
      'email $k',
      () => expect(
        run((s) => (s['email'] as Map)[k] = !((s['email'] as Map)[k] as bool)),
        isNotEmpty,
      ),
    );
  }
  test(
    'slack changed',
    () => expect(
      run((s) => (s['slack'] as Map)['new-members'] = true),
      isNotEmpty,
    ),
  );
}
