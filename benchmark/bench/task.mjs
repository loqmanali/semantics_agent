// spec: B2.1, B3.4 — task text, system prompt and rules copied from an earlier in-house agent harness
// (wording adapted to a desktop Flutter app);
// the arms differ only in the tool list.
import { spawnSync } from "node:child_process"
import path from "node:path"

export const toolPath = path.join(import.meta.dirname, "tool.mjs")

export const task = `Task: in the project settings,
- rename the project to Atlas
- set the visibility to Internal
- make Priya Shah an admin
- remove Tom Becker from the project (confirm when asked)
- in the Email notifications, turn on Deploy failures and turn off Weekly digest. Leave the Slack notifications as they are.
Then save the settings.`

export const system =
  "You operate a desktop app for the user through one command, run with the Bash tool. Do what the user's message asks and follow its rules exactly."

const sections = (text, names) =>
  names
    .map((n) => text.match(new RegExp(`### ${n}\\n[\\s\\S]*?\\n---\\n`))?.[0] ?? "")
    .join("\n")

// spec: B3.1 marionette's own CLI reference (`help-ai`), minus its app-registry
// and native-device sections; the harness supplies --uri.
function marionetteTools(arm) {
  const ref = spawnSync(path.join(import.meta.dirname, "marionette-cli"), ["help-ai"], { encoding: "utf8" }).stdout
  const names = ["get-interactive-elements", "tap", "secondary-tap", "enter-text", "press-key", "press-back-button", "swipe", "scroll-to", "take-screenshots", "get-logs"]
  return `Tools (marionette, a Flutter app driver). Its command reference follows; the connection (--uri) is already supplied, so leave it out and give the command name and its options.
${sections(ref, names)}
- done: finish.

take-screenshots saves a PNG; give -o a file name in your working folder. You may also use the Read tool, only on a screenshot file you saved this way.

Example: node ${toolPath} marionette tap --text "Members"`
}

// spec: B3.2 tapir's own command set (its \`list\`), the interaction subset; no screenshot.
function tapirTools() {
  const keep = ["snap", "find", "observe", "tap", "fill", "type", "clear", "press_key", "scroll", "select_option", "set_checkbox", "wait_for", "double_click", "drag", "focus", "blur", "run", "dismiss_modals", "reset_overlays", "get_routes", "console", "exceptions"]
  const list = spawnSync("dart", ["run", "tapir", "list"], {
    encoding: "utf8",
    cwd: path.join(import.meta.dirname, "..", "bench_app"),
    env: { ...process.env, DOWEL_STATE_FILE: path.join(import.meta.dirname, "tapir-state.json") },
  }).stdout.replace(/\x1b\[[0-9;]*m/g, "")
  const lines = list.split("\n").filter((l) => keep.some((k) => l.trim().startsWith(`tapir:${k} `))).map((l) => `- ${l.trim().replace(/\s{2,}/, ": ")}`)
  return `Tools (tapir, a Flutter app driver; it reads the app's accessibility (Semantics) tree and refs look like [ref=e5]):
${lines.join("\n")}
- help <command>: the command's options, like: help tapir:fill
- done: finish.

Options are written --name=value, like tapir:tap --ref=e5. Add --snapshot=diff to an action to see what changed.

Example: node ${toolPath} tapir tapir:tap --ref=e5`
}

// spec: B3.3 the bridge's own tools: names, descriptions and schemas from an earlier in-house tool set.
function bridgeTools(tools, arm = "bridge") {
  return `Tools (the app's own tools). Each takes its input as one JSON argument:
${tools.map((t) => `- ${t.name}: ${t.description} Input: ${JSON.stringify(t.inputSchema)}`).join("\n")}
- done: finish.

Example: node ${toolPath} ${arm} query '{"text":"Jane"}'`
}

// spec: P12.1 the published semantics_agent_mcp's own tool list (tools/list), unedited.
function packageTools(tools) {
  return `Tools (the published semantics_agent_mcp server's tools; the connection is made for you on every call). Each takes its input as one JSON argument:
${tools.map((t) => `- ${t.name}: ${t.description} Input: ${JSON.stringify(t.inputSchema)}`).join("\n")}
- done: finish.

Example: node ${toolPath} package query '{"text":"Jane"}'`
}

export function prompt(arm, bridgeToolList) {
  const tools = { marionette: marionetteTools, tapir: tapirTools, bridge: () => bridgeTools(bridgeToolList), semantics: () => bridgeTools(bridgeToolList, "semantics"), package: () => packageTools(bridgeToolList) }[arm]()
  const shot = arm === "marionette" ? " (the one exception: the Read tool on a screenshot you saved)" : ""
  return `You are an agent operating a desktop app that is already open: a Flutter app on this computer. Your job is a normal user task in that app.

${task}

Rules:
- Your only way to see or act on the app is this command, run with Bash: node ${toolPath} ${arm} <tool> [args...]
- Do not read, search, list or change any files${shot}, do not run any other command, and do not look at source code. Only that one command, one tool per Bash call.
- Check that everything really has the right value before you save.
- When the task is done, or you give up, run the tool \`done\` exactly once.
- Your final message: succeeded or not, the number of tool calls you made, and anything that went wrong or was hard. Keep it under 120 words.

${tools}`
}
