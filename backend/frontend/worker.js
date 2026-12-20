import { createSession } from "./vm.js"

let session
try {
  session = await createSession()
  self.postMessage({type: "ready", regions: session.regions, prism: session.prism})
} catch (error) {
  self.postMessage({type: "fatal", error: error.message || String(error)})
}
self.onmessage = ({data}) => {
  if (!session || !["preview", "meta"].includes(data.type)) return
  try {
    self.postMessage({type: "result", id: data.id, result: session[data.type](data.payload)})
  } catch (error) {
    // Unexpected runtime failures are separate from ordinary DSL diagnostics.
    self.postMessage({type: "failure", id: data.id, error: error.message || String(error)})
  }
}
