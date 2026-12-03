// spec: B4 — print the results table from runs/<arm>/<n>/result.json
import { existsSync, readFileSync, readdirSync } from "node:fs"
import path from "node:path"

const root = path.join(import.meta.dirname, "runs")
const rows = []
for (const arm of ["marionette", "tapir", "bridge", "semantics", "package"]) {
  const d = path.join(root, arm)
  if (!existsSync(d)) continue
  for (const n of readdirSync(d).sort()) {
    const f = path.join(d, n, "result.json")
    if (existsSync(f)) rows.push(JSON.parse(readFileSync(f, "utf8")))
  }
}
const cols = [
  ["Arm", (r) => r.arm],
  ["Run", (r) => r.run],
  ["Tool calls", (r) => r.calls],
  ["Text read", (r) => `${(r.chars / 1000).toFixed(1)}k`],
  ["Time", (r) => `${r.seconds.toFixed(0)} s`],
  ["Tokens", (r) => `${(r.tokens / 1000).toFixed(1)}k`],
  ["Cost", (r) => `$${r.cost.toFixed(3)}`],
  ["Correct", (r) => (r.correct ? "yes" : "no")],
  ["Saves", (r) => r.saves],
  ["Failed", (r) => r.failures.join("; ")],
]
const cells = [cols.map(([t]) => t), ...rows.map((r) => cols.map(([, f]) => String(f(r))))]
const w = cols.map((_, i) => Math.max(...cells.map((l) => l[i].length)))
console.log(cells.map((l) => l.map((c, i) => c.padEnd(w[i])).join("  ")).join("\n"))
