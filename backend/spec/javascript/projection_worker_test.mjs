import test from "node:test"
import assert from "node:assert/strict"
import {ProjectionClient} from "../../frontend/runtime.js"

const setup = async () => {
  const calls = []
  const worker = {postMessage: message => calls.push(message), terminate() {}}
  const client = new ProjectionClient(worker)
  worker.onmessage({data: {type: "ready", regions: {selection: ["inspector"]}}})
  await client.ready
  return {client, worker, calls}
}

test("worker keeps only one running and one latest queued preview", async () => {
  const {client, worker, calls} = await setup()
  const first = new AbortController()
  const a = client.preview({source: "a"}, first.signal)
  const canceledA = assert.rejects(a, {name: "AbortError"})
  first.abort()
  const b = client.preview({source: "b"})
  const canceledB = assert.rejects(b, {name: "AbortError"})
  const c = client.preview({source: "c"})
  await canceledA
  await canceledB
  assert.deepEqual(calls.map(call => call.payload.source), ["a"])
  worker.onmessage({data: {type:"result", id:calls[0].id, result:{ok:true}}})
  assert.deepEqual(calls.map(call => call.payload.source), ["a","c"])
  worker.onmessage({data: {type:"result", id:calls[1].id, result:{ok:true}}})
  assert.deepEqual(await c, {ok:true})
  client.close()
})

test("worker error rejects pending work and closes transport", async () => {
  const {client, worker} = await setup()
  const pending = client.preview({source: "a"})
  const rejected = assert.rejects(pending, /broken/)
  worker.onerror({message: "broken"})
  await rejected
  await assert.rejects(client.preview({source: "b"}), /closed/)
})


test("structured meta requests use the same bounded worker transport", async () => {
  const {client, worker, calls} = await setup()
  const pending = client.meta({source: "domain :test do\nend"})
  assert.equal(calls[0].type, "meta")
  worker.onmessage({data: {type: "result", id: calls[0].id, result: {ok: true}}})
  assert.deepEqual(await pending, {ok: true})
  client.close()
})
