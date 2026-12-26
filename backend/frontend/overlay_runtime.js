// The trusted parent downloads immutable artifacts, but never executes them.
// A sandboxed, opaque-origin frame owns a blob worker under a deny-network CSP.
const FRAME = `<!doctype html><meta charset="utf-8">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline' 'wasm-unsafe-eval' blob:; worker-src blob:; connect-src 'none'; base-uri 'none'; form-action 'none'; frame-src 'none'">
<script>
addEventListener("message", function initialize(event) {
  if (event.source !== parent || event.data?.type !== "initialize" || event.ports.length !== 1) return;
  removeEventListener("message", initialize);
  const port = event.ports[0];
  try {
    const url = URL.createObjectURL(new Blob([event.data.worker], {type: "text/javascript"}));
    const worker = new Worker(url);
    worker.onmessage = ({data}) => port.postMessage(data);
    worker.onerror = () => port.postMessage({type:"failure", error:"Guest worker failed"});
    port.onmessage = ({data}) => { if (data?.type === "run") worker.postMessage(data); };
    worker.postMessage({type:"initialize", wasm:event.data.wasm, overlay:event.data.overlay}, [event.data.wasm]);
  } catch (error) {
    port.postMessage({type:"failure", error:String(error.message || error)});
  }
});
<\/script>`
const MAX_COMPRESSED = 8 * 1024 * 1024
const MAX_EXPANDED = 18 * 1024 * 1024
const digestOf = async bytes => Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256", bytes)), n => n.toString(16).padStart(2, "0")).join("")

export async function decodeOverlay(bytes, digest) {
  if (!(bytes instanceof ArrayBuffer) || bytes.byteLength > MAX_COMPRESSED || !/^[0-9a-f]{64}$/.test(digest)) throw new Error("Invalid overlay artifact")
  if (await digestOf(bytes) !== digest) throw new Error("Overlay checksum mismatch")
  const reader = new Blob([bytes]).stream().pipeThrough(new DecompressionStream("gzip")).getReader()
  const chunks = []; let size = 0
  try {
    while (true) {
      const {done, value} = await reader.read()
      if (done) break
      size += value.byteLength
      if (size > MAX_EXPANDED) throw new Error("Overlay expands beyond limit")
      chunks.push(value)
    }
  } finally { await reader.cancel().catch(() => {}) }
  const data = JSON.parse(await new Blob(chunks).text())
  if (data.format !== 1 || typeof data.ruby !== "string" || !Array.isArray(data.manifest) ||
      !Array.isArray(data.resolved) || typeof data.files !== "object" || data.files === null || Array.isArray(data.files)) throw new Error("Invalid overlay content")
  return data
}

// SVG is displayed only as an image resource. Do not insert guest markup into
// the application's document, SVG DOM, iframe, object or embed.
export function svgArtifact(artifact) {
  if (artifact?.type !== "image/svg+xml" || typeof artifact.data !== "string" ||
      new TextEncoder().encode(artifact.data).byteLength > 2 * 1024 * 1024 ||
      !/^\s*<svg(?:\s|>)/.test(artifact.data)) return null
  return {type: "image/svg+xml", data: artifact.data}
}

export async function bootOverlay({artifactUrl, digest, descriptor, signal}) {
  const [artifact, wasm, worker] = await Promise.all([
    fetch(artifactUrl, {credentials:"same-origin", signal}),
    fetch(new URL("./ruby.wasm", import.meta.url), {signal}),
    fetch(new URL("./overlay_worker.bundle.js", import.meta.url), {signal})
  ])
  if (![artifact, wasm, worker].every(response => response.ok)) throw new Error("Unable to download overlay or Ruby guest")
  const overlay = await decodeOverlay(await artifact.arrayBuffer(), digest)
  const canonical = value => Array.isArray(value) ? value.map(canonical) : value && typeof value === "object" ?
    Object.fromEntries(Object.keys(value).sort().map(key => [key, canonical(value[key])])) : value
  const same = (a, b) => JSON.stringify(canonical(a)) === JSON.stringify(canonical(b))
  if (overlay.ruby !== descriptor.ruby || !same(overlay.manifest, descriptor.manifest) || !same(overlay.resolved, descriptor.resolved)) throw new Error("Overlay metadata differs from approved sources")
  const wasmBytes = await wasm.arrayBuffer(), workerSource = await worker.text()
  if (signal?.aborted) throw new DOMException("Aborted", "AbortError")
  const frame = document.createElement("iframe")
  frame.setAttribute("sandbox", "allow-scripts")
  frame.setAttribute("aria-hidden", "true")
  frame.hidden = true
  frame.srcdoc = FRAME
  const channel = new MessageChannel()
  let pending, closed = false, timer
  const close = (error = new Error("Guest closed")) => {
    if (closed) return
    closed = true
    clearTimeout(timer)
    frame.remove(); channel.port1.close()
    pending?.reject(error); pending = null
    signal?.removeEventListener("abort", abort)
  }
  const abort = () => close(new DOMException("Aborted", "AbortError"))
  signal?.addEventListener("abort", abort, {once:true})
  const wait = (expected, send) => new Promise((resolve, reject) => {
    if (closed || pending) { reject(new Error("Guest unavailable or busy")); return }
    pending = {expected, resolve, reject}
    timer = setTimeout(() => close(new Error("Guest execution timed out")), 15000)
    try { send() } catch (error) { close(error) }
  })
  channel.port1.onmessage = ({data}) => {
    if (!pending || !data || typeof data !== "object") return
    if (data.type === "failure") { close(new Error(String(data.error).slice(0, 4000))); return }
    if (data.type !== pending.expected) return
    const {resolve} = pending; pending = null; clearTimeout(timer)
    if (data.type === "ready") resolve()
    else resolve({
      ok: data.result?.ok === true,
      output: typeof data.result?.output === "string" ? data.result.output.slice(0, 16000) : "",
      result: typeof data.result?.result === "string" ? data.result.result.slice(0, 16000) : "",
      error: typeof data.result?.error === "string" ? data.result.error.slice(0, 4000) : "",
      artifact: svgArtifact(data.result?.artifact)
    })
  }
  await wait("ready", () => {
    frame.addEventListener("load", () => {
      if (!closed) frame.contentWindow.postMessage({type:"initialize", worker:workerSource, wasm:wasmBytes, overlay}, "*", [channel.port2, wasmBytes])
    }, {once:true})
    document.body.append(frame)
  })
  return {run: source => wait("result", () => channel.port1.postMessage({type:"run", source})), close}
}
