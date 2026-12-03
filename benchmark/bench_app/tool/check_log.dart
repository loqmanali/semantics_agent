// spec: B2.3, B4 — score a save log: dart run tool/check_log.dart <log.jsonl>
// Prints {"correct":bool,"saves":n,"failures":[...]}. A missing log is zero saves.
import 'dart:convert';
import 'dart:io';

import 'package:bench_app/check.dart';

void main(List<String> args) {
  final f = File(args.first);
  final saves = f.existsSync()
      ? [
          for (final l in f.readAsLinesSync().where((l) => l.trim().isNotEmpty))
            (jsonDecode(l) as Map).cast<String, Object?>(),
        ]
      : <Map<String, Object?>>[];
  final failures = checkSaves(saves);
  stdout.writeln(
    jsonEncode({
      'correct': failures.isEmpty,
      'saves': saves.length,
      'failures': failures,
    }),
  );
}
