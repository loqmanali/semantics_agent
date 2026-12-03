// The one command an agent runs: node tool.mjs <arm> <tool> [args...]
// spec: B3.4 (one command), B4 (every call and its characters are logged).
// The harness writes current.json ({arm, uri, runDir, appDir}); this reads it.
import { spawnSync } from "node:child_process"
import { appendFileSync, readFileSync } from "node:fs"
import path from "node:path"
import { withServer } from "./mcp.mjs"
import { connect, mainIsolate } from "./vm.mjs"

const here = import.meta.dirname
const [arm, tool, ...args] = process.argv.slice(2)
const cur = JSON.parse(readFileSync(path.join(here, "current.json"), "utf8"))

async function run() {
  if (tool === "done") return "ok"
  if (arm !== cur.arm) return `The ${arm} app isn't running.`
  if (arm === "package") {
    // The published MCP server; each call connects first (the server's state dies with the process).
    return withServer(async ({ call }) => {
      const hello = await call("connect", { uri: cur.uri })
      return tool === "connect" ? hello : call(tool, JSON.parse(args[0] ?? "{}"))
    })
  }
  if (arm === "bridge" || arm === "semantics") {
    const vm = await connect(cur.uri)
    try {
      const isolateId = await mainIsolate(vm, "ext.bench.snapshot")
      const r =
        tool === "snapshot"
          ? await vm.call("ext.bench.snapshot", { isolateId })
          : await vm.call("ext.bench.invoke", { isolateId, tool, input: args[0] ?? "{}" })
      return JSON.parse(r.json ?? JSON.stringify(r)).text ?? JSON.stringify(r)
    } finally {
      vm.close()
    }
  }
  const spawned =
    arm === "marionette"
      ? spawnSync(path.join(here, "marionette-cli"), ["--uri", cur.uri, "--timeout", "15", tool, ...args], { encoding: "utf8" })
      : spawnSync("dart", ["run", "tapir", tool, ...args], {
          encoding: "utf8",
          cwd: path.join(here, "..", "bench_app"),
          env: { ...process.env, DOWEL_STATE_FILE: path.join(here, "tapir-state.json") },
        })
  return (spawned.stdout ?? "") + (spawned.stderr ?? "")
}

let out
try {
  out = await run()
} catch (e) {
  out = `Error: ${e.message}`
}
appendFileSync(
  path.join(cur.runDir, "calls.jsonl"),
  JSON.stringify({ at: Date.now(), tool, args, chars: out.length, out }) + "\n"
)
console.log(out)
