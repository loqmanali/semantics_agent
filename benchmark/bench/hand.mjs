// Hand-test helper: node hand.mjs <arm> then run tool.mjs by hand; Ctrl-C stops the app.
import { launch } from "./app.mjs"
import path from "node:path"
const arm = process.argv[2]
const app = await launch(arm, path.join(import.meta.dirname, "runs", "hand", arm))
console.log("up", app.uri)
process.on("SIGTERM", async () => { await app.stop(); process.exit(0) })
await new Promise(() => {})
