// Browser transport for one Ruby VM in a dedicated worker. The queue is
// bounded: one running preview and at most one latest pending preview.
export class ProjectionClient {
  constructor(worker) {
    this.worker = worker
    this.serial = 0
    this.active = null
    this.pending = null
    this.closed = false
    this.ready = new Promise((resolve, reject) => {
      this.resolveReady = resolve
      this.rejectReady = reject
    })
    this.worker.onmessage = ({data}) => this.receive(data)
    this.worker.onerror = error => this.close(new Error(error.message || "Ruby worker failed"))
  }
  receive(data) {
    if (this.closed) return
    if (data.type === "ready") {
      this.regions = data.regions
      this.prism = data.prism
      this.resolveReady(this)
      this.pump()
      return
    }
    if (data.type === "fatal") { this.close(new Error(data.error)); return }
    if (this.active?.id !== data.id) return
    const job = this.active
    this.active = null
    job.cleanup()
    if (!job.aborted) {
      if (data.type === "result") job.resolve(data.result)
      else job.reject(new Error(data.error || "Ruby projection failed"))
    }
    this.pump()
  }
  invalidate(signal) {
    const regions = this.regions?.[signal]
    if (!regions) throw new Error("Unknown presentation signal " + signal)
    return regions
  }
  preview(payload, signal) { return this.enqueue("preview", payload, signal) }
  meta(payload, signal) { return this.enqueue("meta", payload, signal) }
  enqueue(type, payload, signal) {
    if (this.closed) return Promise.reject(new Error("Ruby worker closed"))
    if (signal?.aborted) return Promise.reject(new DOMException("Superseded", "AbortError"))
    return new Promise((resolve, reject) => {
      const job = {id: ++this.serial, type, payload, resolve, reject, aborted: false}
      const abort = () => {
        job.aborted = true
        job.cleanup()
        job.reject(new DOMException("Superseded", "AbortError"))
        if (this.pending === job) this.pending = null
      }
      job.cleanup = () => signal?.removeEventListener("abort", abort)
      job.cancel = abort
      signal?.addEventListener("abort", abort, {once: true})
      this.pending?.cancel()
      this.pending = job
      this.pump()
    })
  }
  pump() {
    if (!this.regions || this.active || !this.pending || this.closed) return
    this.active = this.pending
    this.pending = null
    try {
      this.worker.postMessage({type: this.active.type, id: this.active.id, payload: this.active.payload})
    } catch (error) {
      this.close(error)
    }
  }
  close(error = new Error("Ruby worker closed")) {
    if (this.closed) return
    this.closed = true
    this.rejectReady(error)
    for (const job of [this.active, this.pending]) {
      if (!job) continue
      job.cleanup()
      if (!job.aborted) job.reject(error)
    }
    this.active = this.pending = null
    this.worker.terminate()
  }
}

export async function boot() {
  const worker = new Worker(new URL("./worker.js", import.meta.url), {type: "module"})
  const client = new ProjectionClient(worker)
  return client.ready
}
