// spec: P7.2, P7.5 the pure parts of discovery
import 'package:semantics_agent_mcp/src/discover.dart';
import 'package:test/test.dart';

void main() {
  test('daemons come from the --list JSON; junk gives none', () {
    expect(
      parseDaemons(
        '[{"wsUri":"ws://127.0.0.1:1/a=","pid":1,"workspaceRoot":"/w"},'
        '{"pid":2},{"wsUri":"ws://127.0.0.1:2/b="}]',
      ),
      [
        ('ws://127.0.0.1:1/a=', '/w'),
        ('ws://127.0.0.1:2/b=', 'unknown workspace'),
      ],
    );
    expect(parseDaemons('not json'), isEmpty);
    expect(parseDaemons('{}'), isEmpty);
    expect(parseDaemons(''), isEmpty);
  });

  test('VM services come from the getVmServices reply', () {
    expect(
      parseVmServices({
        'result': {
          'vmServices': [
            {'uri': 'ws://127.0.0.1:3/c=/ws', 'name': 'App'},
            {'uri': 'ws://127.0.0.1:4/d=/ws'},
            {'name': 'no uri'},
          ],
        },
      }),
      [('ws://127.0.0.1:3/c=/ws', 'App'), ('ws://127.0.0.1:4/d=/ws', null)],
    );
    expect(parseVmServices({'error': {}}), isEmpty);
    expect(parseVmServices(null), isEmpty);
  });

  test('the same address is listed once', () {
    final apps = dedupe(const [
      FoundApp('/w', 'ws://x/ws', 'A'),
      FoundApp('/other', 'ws://x/ws', null),
      FoundApp('/w', 'ws://y/ws', null),
    ]);
    expect(apps.map((a) => a.uri), ['ws://x/ws', 'ws://y/ws']);
    expect('${apps.first}', 'A, workspace /w, address ws://x/ws');
  });
}
