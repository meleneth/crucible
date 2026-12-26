import test from "node:test"
import assert from "node:assert/strict"
import {createHash} from "node:crypto"
import {gzipSync} from "node:zlib"
import {readFileSync} from "node:fs"
import {decodeOverlay,svgArtifact} from "../../frontend/overlay_runtime.js"
const payload = {format:1, ruby:"4.0.10", manifest:[], resolved:[], files:{"gems/test/lib/test.rb":"Zm9v"}}
const artifact = () => {
  const bytes = gzipSync(JSON.stringify(payload))
  return {bytes:bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.length), digest:createHash("sha256").update(bytes).digest("hex")}
}
test("overlay is checksum-verified before decompression", async () => {
  const {bytes,digest} = artifact()
  assert.deepEqual(await decodeOverlay(bytes,digest),payload)
  await assert.rejects(decodeOverlay(bytes,"0".repeat(64)),/checksum mismatch/)
})
test("rejects decompression bombs and malformed content", async () => {
  const compact = gzipSync("a".repeat(19*1024*1024))
  const digest = createHash("sha256").update(compact).digest("hex")
  await assert.rejects(decodeOverlay(compact.buffer.slice(compact.byteOffset,compact.byteOffset+compact.length),digest),/expands beyond limit/)
})
test("guest is separate from the trusted worker and has deny-network CSP", () => {
  const source = readFileSync(new URL("../../frontend/overlay_runtime.js",import.meta.url),"utf8")
  assert.match(source,/setAttribute\("sandbox", "allow-scripts"\)/)
  assert.match(source,/connect-src 'none'/)
  assert.match(source,/worker-src blob:/)
  assert.doesNotMatch(source,/allow-same-origin/)
  assert.match(source,/new MessageChannel/)
})

test("guest SVG preview is bounded and used only as an image", () => {
  const data = '<svg xmlns="http://www.w3.org/2000/svg"></svg>'
  assert.deepEqual(svgArtifact({type:"image/svg+xml",data}),{type:"image/svg+xml",data})
  assert.equal(svgArtifact({type:"text/html",data}),null)
  assert.equal(svgArtifact({type:"image/svg+xml",data:"<script>bad()</script>"}),null)
  assert.equal(svgArtifact({type:"image/svg+xml",data:"<svg>"+"a".repeat(2*1024*1024)}),null)
  const source = readFileSync(new URL("../../app/javascript/controllers/workbench_controller.js",import.meta.url),"utf8")
  assert.match(source,/URL.createObjectURL\(new Blob/)
  assert.match(source,/preview.src = this.svgUrl/)
  assert.match(source,/URL.revokeObjectURL/)
})
