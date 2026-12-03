// One benchmark run: node run.mjs <marionette|tapir|bridge|semantics|package> <n>
// spec: B3.4 (same model/task/system prompt, one command tool, empty folder),
// B4 (calls, chars, wall time, tokens, cost, correct). Raw logs: runs/<arm>/<n>/.
import { spawn, spawnSync } from "node:child_process"
import { appendFileSync, existsSync, mkdirSync, readFileSync, writeFileSync, copyFileSync } from "node:fs"
import path from "node:path"
import { launch, saveLog } from "./app.mjs"
import { withServer } from "./mcp.mjs"
import { prompt, system, toolPath } from "./task.mjs"

const here = import.meta.dirname
const [arm, n] = process.argv.slice(2)
if (!["marionette", "tapir", "bridge", "semantics", "package"].includes(arm) || !n) {
  console.error("usage: node run.mjs <marionette|tapir|bridge|semantics|package> <n>")
  process.exit(1)
}
// Pilot limit: never more than MAX_CLAUDE_RUNS invocations in total.
const MAX_CLAUDE_RUNS = Number(process.env.MAX_CLAUDE_RUNS ?? 3)
const counter = path.join(here, "runs", "claude-runs.txt")
const used = existsSync(counter) ? readFileSync(counter, "utf8").split("\n").filter(Boolean).length : 0
if (used >= MAX_CLAUDE_RUNS) {
  console.error(`${used} claude runs already used (limit ${MAX_CLAUDE_RUNS}).`)
  process.exit(1)
}

const runDir = path.join(here, "runs", arm, n)
const cwd = path.join(runDir, "cwd")
mkdirSync(cwd, { recursive: true })
const app = await launch(arm, runDir)
let stopped
const stop = () => (stopped ??= app.stop())
for (const s of ["SIGINT", "SIGTERM"]) process.on(s, async () => { await stop(); process.exit(1) })

try {
  const bridgeTools =
    arm === "package"
      ? await withServer(({ list }) => list())
      : JSON.parse(readFileSync(path.join(here, arm === "semantics" ? "semantics-tools.json" : "bridge-tools.json"), "utf8"))
  const text = prompt(arm, bridgeTools)
  writeFileSync(path.join(runDir, "prompt.txt"), text)
  const env = { ...process.env }
  const tools = arm === "marionette" ? ["Bash", "Read"] : ["Bash"]
  const allowed = [`Bash(node ${toolPath}:*)`, ...(arm === "marionette" ? ["Read"] : [])]
  const args = [
    "-p", text, "--system-prompt", system, "--model", "sonnet",
    "--output-format", "stream-json", "--verbose",
    "--tools", tools.join(","), "--allowedTools", ...allowed,
    "--disable-slash-commands", "--strict-mcp-config", "--setting-sources", "project",
    "--no-session-persistence",
  ]
  appendFileSync(counter, `${new Date().toISOString()} ${arm} ${n}\n`)
  const started = Date.now()
  const raw = await new Promise((resolve) => {
    const child = spawn(process.env.CLAUDE_BIN ?? "claude", args, { cwd, env, stdio: ["ignore", "pipe", "pipe"] })
    let out = ""
    child.stdout.on("data", (c) => (out += c))
    child.stderr.on("data", (c) => (out += `\n[stderr] ${c}`))
    child.on("close", () => resolve(out))
  })
  const seconds = (Date.now() - started) / 1000
  writeFileSync(path.join(runDir, "claude.jsonl"), raw)

  const events = raw.split("\n").filter((l) => l.startsWith("{")).map((l) => { try { return JSON.parse(l) } catch { return null } }).filter(Boolean)
  const result = events.findLast((e) => e.type === "result") ?? {}
  const u = result.usage ?? {}
  const calls = existsSync(path.join(runDir, "calls.jsonl"))
    ? readFileSync(path.join(runDir, "calls.jsonl"), "utf8").split("\n").filter(Boolean).map((l) => JSON.parse(l))
    : []
  const log = saveLog(arm)
  if (existsSync(log)) copyFileSync(log, path.join(runDir, "save.jsonl"))
  await stop() // the app must be gone before scoring
  const scored = JSON.parse(
    spawnSync("dart", ["run", "tool/check_log.dart", log], {
      cwd: path.join(here, "..", "bench_app"),
      encoding: "utf8",
      env: { ...process.env },
    }).stdout
  )
  const measured = {
    arm,
    run: Number(n),
    calls: calls.length, // incl. the final `done`, as the study counts
    chars: calls.reduce((s, c) => s + c.chars, 0),
    seconds,
    tokens:
      (u.input_tokens ?? 0) + (u.cache_read_input_tokens ?? 0) + (u.cache_creation_input_tokens ?? 0) + (u.output_tokens ?? 0),
    cost: result.total_cost_usd ?? 0,
    correct: scored.correct,
    saves: scored.saves,
    failures: scored.failures,
    done: calls.some((c) => c.tool === "done"),
    turns: result.num_turns,
    isError: !!result.is_error,
    message: result.result ?? "",
  }
  writeFileSync(path.join(runDir, "result.json"), JSON.stringify(measured, null, 2))
  console.log(JSON.stringify(measured, null, 2))
} catch (e) {
  console.error(e)
} finally {
  await stop()
}
