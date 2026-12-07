// spec: P12.1 — speak MCP over stdio to the published semantics_agent_mcp server
// (`dart pub global activate semantics_agent_mcp 0.1.4` for the 2026-12-04 runs; the
// 2026-12-07 runs used 0.1.5 from source, P18.1). One short-lived server per call:
// the server keeps its connection in memory, so each call connects first.
// spec: P18.1 SEMANTICS_AGENT_MCP_CMD, split on spaces, starts another server, like the
// local source: "/abs/path/to/scripts/semantics-agent-mcp.sh".
import { spawn } from "node:child_process"

export async function withServer(fn) {
  const [cmd, ...args] = (process.env.SEMANTICS_AGENT_MCP_CMD ?? "dart pub global run semantics_agent_mcp").split(" ")
  const child = spawn(cmd, args, { stdio: ["pipe", "pipe", "ignore"] })
  let id = 0, buf = ""
  const pending = new Map()
  child.stdout.on("data", (c) => {
    buf += c
    let i
    while ((i = buf.indexOf("\n")) >= 0) {
      const line = buf.slice(0, i); buf = buf.slice(i + 1)
      try { const m = JSON.parse(line); pending.get(m.id)?.(m); pending.delete(m.id) } catch {}
    }
  })
  const rpc = (method, params = {}) =>
    new Promise((ok, no) => {
      const t = setTimeout(() => no(new Error(`${method} timed out`)), 150000)
      pending.set(++id, (m) => { clearTimeout(t); m.error ? no(new Error(JSON.stringify(m.error))) : ok(m.result) })
      child.stdin.write(JSON.stringify({ jsonrpc: "2.0", id, method, params }) + "\n")
    })
  try {
    await rpc("initialize", { protocolVersion: "2025-03-26", capabilities: {}, clientInfo: { name: "bench", version: "1" } })
    child.stdin.write(JSON.stringify({ jsonrpc: "2.0", method: "notifications/initialized" }) + "\n")
    const call = async (name, args = {}) => {
      const r = await rpc("tools/call", { name, arguments: args })
      return r.content.map((c) => c.text ?? "").join("\n")
    }
    return await fn({ call, list: async () => (await rpc("tools/list")).tools })
  } finally {
    child.kill()
  }
}
