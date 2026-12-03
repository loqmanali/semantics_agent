// spec: B3 — minimal VM-service JSON-RPC client (Node's global WebSocket).
export async function connect(uri) {
  const ws = new WebSocket(uri)
  await new Promise((ok, no) => {
    ws.onopen = ok
    ws.onerror = () => no(new Error(`cannot connect to ${uri}`))
  })
  let id = 0
  const pending = new Map()
  ws.onmessage = (e) => {
    const m = JSON.parse(e.data)
    const p = pending.get(m.id)
    if (!p) return
    pending.delete(m.id)
    m.error ? p.no(new Error(JSON.stringify(m.error))) : p.ok(m.result)
  }
  const call = (method, params = {}) =>
    new Promise((ok, no) => {
      pending.set(++id, { ok, no })
      ws.send(JSON.stringify({ jsonrpc: "2.0", id, method, params }))
    })
  return { call, close: () => ws.close() }
}

/** The app's main isolate id (the one that has the extension). */
export async function mainIsolate(vm, ext) {
  const { isolates } = await vm.call("getVM")
  for (const i of isolates) {
    const iso = await vm.call("getIsolate", { isolateId: i.id })
    if (iso.extensionRPCs?.includes(ext)) return i.id
  }
  throw new Error(`no isolate has ${ext}`)
}
