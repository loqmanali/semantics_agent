// spec: P2.1 the command an MCP client starts: MCP over stdio.
import 'dart:io';

import 'package:dart_mcp/stdio.dart';
import 'package:semantics_agent_mcp/semantics_agent_mcp.dart';

Future<void> main() async {
  final server = SemanticsAgentServer(
    stdioChannel(input: stdin, output: stdout),
  );
  await server.done; // the client closed stdin
  exit(0);
}
