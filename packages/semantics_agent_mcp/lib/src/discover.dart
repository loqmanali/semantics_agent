// spec: P7.2 (find running apps through the Dart Tooling Daemons), P7.3 (one, several, none)
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:vm_service/vm_service.dart';
import 'package:vm_service/vm_service_io.dart';

/// A running app that registered the package's extension.
class FoundApp {
  const FoundApp(this.workspaceRoot, this.uri, this.name);
  final String workspaceRoot;
  final String uri; // ws:// address of its VM service
  final String? name;

  @override
  String toString() =>
      '${name == null ? '' : '$name, '}workspace $workspaceRoot, address $uri';
}

/// The daemons in `dart tooling-daemon --list --machine` output: (wsUri, workspaceRoot).
/// Anything that is not that shape gives an empty list.
List<(String, String)> parseDaemons(String output) {
  try {
    return [
      for (final d in jsonDecode(output) as List)
        if (d is Map && d['wsUri'] is String)
          (
            d['wsUri'] as String,
            '${d['workspaceRoot'] ?? 'unknown workspace'}',
          ),
    ];
  } catch (_) {
    return [];
  }
}

/// The VM services in a daemon's `ConnectedApp.getVmServices` reply: (uri, name).
List<(String, String?)> parseVmServices(Object? reply) {
  final result = reply is Map ? reply['result'] : null;
  final list = result is Map ? result['vmServices'] : null;
  return [
    if (list is List)
      for (final s in list)
        if (s is Map && s['uri'] is String)
          (s['uri'] as String, s['name'] as String?),
  ];
}

/// The apps among [found] to offer, the same address only once.
List<FoundApp> dedupe(Iterable<FoundApp> found) {
  final seen = <String>{};
  return [
    for (final a in found)
      if (seen.add(a.uri)) a,
  ];
}

const _probeTimeout = Duration(seconds: 3);

/// Every running app with the extension, found through the tooling daemons
/// of this machine. [hasExtension] says whether a VM service has it. A daemon
/// or app that does not answer in time is skipped without a word.
Future<List<FoundApp>> discoverApps(
  Future<bool> Function(VmService vm) hasExtension,
) async {
  final String out;
  try {
    out = (await Process.run(Platform.resolvedExecutable, [
      'tooling-daemon',
      '--list',
      '--machine',
    ]).timeout(const Duration(seconds: 10))).stdout.toString();
  } catch (_) {
    return [];
  }
  Future<List<FoundApp>> probe((String, String) daemon) async {
    final (wsUri, root) = daemon;
    WebSocket? socket;
    try {
      socket = await WebSocket.connect(wsUri).timeout(_probeTimeout);
      socket.add(
        jsonEncode({
          'jsonrpc': '2.0',
          'id': 1,
          'method': 'ConnectedApp.getVmServices',
        }),
      );
      final reply = jsonDecode(
        (await socket.first.timeout(_probeTimeout)) as String,
      );
      final apps = await Future.wait([
        for (final (uri, name) in parseVmServices(reply))
          () async {
            VmService? vm;
            try {
              vm = await vmServiceConnectUri(uri).timeout(_probeTimeout);
              return await hasExtension(vm).timeout(_probeTimeout)
                  ? FoundApp(root, uri, name)
                  : null;
            } catch (_) {
              return null;
            } finally {
              try {
                await vm?.dispose();
              } catch (_) {}
            }
          }(),
      ]);
      return [for (final a in apps) ?a];
    } catch (_) {
      return [];
    } finally {
      try {
        await socket?.close();
      } catch (_) {}
    }
  }

  return dedupe(
    (await Future.wait(parseDaemons(out).map(probe))).expand((l) => l),
  );
}
