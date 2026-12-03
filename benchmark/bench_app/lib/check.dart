// spec: B2.2, B2.3
/// Returns the list of failed conditions; empty means correct.
List<String> checkSaves(List<Map<String, Object?>> saves) {
  if (saves.length != 1) return ['save count ${saves.length}, expected 1'];
  final s = saves.single;
  final fails = <String>[];
  if (s['name'] != 'Atlas') fails.add('name ${s['name']}');
  if (s['visibility'] != 'internal') fails.add('visibility ${s['visibility']}');
  final members = (s['members'] as List).cast<Map>();
  if (members.length != 23) fails.add('members ${members.length}');
  if (members.any((m) => m['id'] == 'tom-becker')) {
    fails.add('tom-becker present');
  }
  for (final m in members) {
    final want = (m['id'] == 'ada-okafor' || m['id'] == 'priya-shah')
        ? 'admin'
        : 'member';
    if (m['role'] != want) fails.add('${m['id']} role ${m['role']}');
  }
  void eq(String k, Map want) {
    final got = s[k] as Map?;
    if (got == null ||
        got.length != want.length ||
        want.entries.any((e) => got[e.key] != e.value)) {
      fails.add('$k $got');
    }
  }

  eq('email', {
    'deploy-failures': true,
    'weekly-digest': false,
    'mentions': true,
  });
  eq('slack', {'deploy-failures': true, 'new-members': false});
  return fails;
}
