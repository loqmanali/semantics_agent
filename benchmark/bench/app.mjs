// spec: B3, B4 — launch one arm's prebuilt debug .app (faster than `flutter run`),
// wait for its VM service, write current.json (+ tapir's session file), stop it.
import { spawn } from "node:child_process"
import { createWriteStream, mkdirSync, rmSync, writeFileSync } from "node:fs"
import path from "node:path"

const here = import.meta.dirname

export const saveLog = (arm) => path.join(here, "save", `${arm}.jsonl`)

export async function launch(arm, runDir) {
  mkdirSync(runDir, { recursive: true })
  rmSync(saveLog(arm), { force: true }) // a stale line would count as a second save
  const bin = path.join(here, "apps", arm, "bench_app.app/Contents/MacOS/bench_app")
  const child = spawn(bin, [], { stdio: ["ignore", "pipe", "pipe"] })
  const log = createWriteStream(path.join(runDir, "app.log"))
  let text = ""
  const feed = (c) => { text += c; log.write(c) }
  child.stdout.on("data", feed)
  child.stderr.on("data", feed)
  let uri
  for (let i = 0; i < 120 && !uri; i++) {
    const m = text.match(/listening on (http:\/\/127\.0\.0\.1:\d+\/[^\s/]*\/?)/)
    if (m) uri = m[1].replace("http://", "ws://").replace(/\/?$/, "/ws")
    else await new Promise((r) => setTimeout(r, 500))
  }
  if (!uri) { child.kill(); throw new Error("no VM service URI within 60 s") }
  await new Promise((r) => setTimeout(r, 1500)) // first frame
  writeFileSync(path.join(here, "current.json"), JSON.stringify({ arm, uri, runDir }))
  writeFileSync(path.join(here, "tapir-state.json"), JSON.stringify({
    pid: child.pid, stdinPipe: "/dev/null", stdinHolderPid: child.pid, vmServiceUri: uri,
    webPort: 0, startedAt: new Date().toISOString(), profile: "debug",
    projectRoot: path.join(here, "..", "bench_app"), device: "macos",
  }))
  return {
    uri,
    stop: async () => {
      child.kill("SIGTERM")
      await new Promise((r) => { child.once("close", r); setTimeout(() => { child.kill("SIGKILL"); r() }, 4000) })
      log.end()
    },
  }
}
