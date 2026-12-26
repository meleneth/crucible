import {buildSync} from "esbuild"
import {createHash} from "node:crypto"
import {readFileSync, readdirSync, mkdirSync, mkdtempSync, writeFileSync, cpSync, renameSync, rmSync, existsSync} from "node:fs"
import {join, resolve, relative} from "node:path"
import {fileURLToPath} from "node:url"

const frontend = fileURLToPath(new URL(".", import.meta.url))
const backend = resolve(frontend, "..")
const [carbnRoot, wasmFile] = process.argv.slice(2)
if (!carbnRoot || !wasmFile) throw new Error("Expected Carbn gem root and exact Ruby WASM binary")
const files = {}
function addTree(root, dir = root) {
  for (const entry of readdirSync(dir, {withFileTypes: true}).sort((a, b) => a.name.localeCompare(b.name))) {
    const path = join(dir, entry.name)
    if (entry.isDirectory()) addTree(root, path)
    else if (entry.name.endsWith(".rb")) add("lib/" + relative(root, path), path)
  }
}
function add(name, path) {
  if (Object.hasOwn(files, name)) throw new Error("Duplicate packaged path " + name)
  files[name] = readFileSync(path, "utf8")
}
addTree(join(carbnRoot, "lib"))
addTree(resolve(backend, "../gems/crucible/lib"))
addTree(resolve(backend, "../gems/crucible-charts/lib"))
add("lib/workbench_preview.rb", join(backend, "app/services/workbench_preview.rb"))
add("lib/reactivity.rb", join(frontend, "reactivity.rb"))
add("lib/projection.rb", join(frontend, "projection.rb"))
const expected = {
  ruby: readFileSync(join(backend, ".ruby-version"), "utf8").trim().replace(/^ruby-/, ""),
  prism: readFileSync(join(backend, "Gemfile.lock"), "utf8").match(/^    prism \((\d+\.\d+\.\d+)\)$/m)?.[1]
}
if (!expected.ruby || !expected.prism) throw new Error("Missing exact Rails runtime versions")
const filesJSON = JSON.stringify(files)
const versionsJSON = JSON.stringify(expected)
const hash = createHash("sha256")
for (const value of [filesJSON, versionsJSON, readFileSync(wasmFile), readFileSync(join(frontend, "package-lock.json")),
  ...["runtime.js", "vm.js", "worker.js", "overlay_runtime.js", "overlay_worker.js", "package.mjs"].map(name => readFileSync(join(frontend, name)))]) hash.update(value)
const version = hash.digest("hex").slice(0, 24)
const root = join(backend, "public/carbn")
mkdirSync(root, {recursive: true})
const out = join(root, version)
if (!existsSync(out)) {
  const staging = mkdtempSync(join(root, ".build-"))
  try {
    mkdirSync(join(staging, "vendor"), {recursive:true})
    cpSync(join(frontend, "node_modules/@ruby/wasm-wasi/dist/esm"), join(staging, "vendor/ruby-wasm-wasi"), {recursive:true})
    cpSync(join(frontend, "node_modules/@bjorn3/browser_wasi_shim/dist"), join(staging, "vendor/wasi"), {recursive:true})
    for (const name of ["runtime.js", "vm.js", "worker.js", "overlay_runtime.js", "overlay_worker.js"]) cpSync(join(frontend, name), join(staging, name))
    buildSync({entryPoints: [join(staging, "overlay_worker.js")], bundle: true, platform: "browser", format: "iife", outfile: join(staging, "overlay_worker.bundle.js")})
    rmSync(join(staging, "overlay_worker.js"))
    cpSync(wasmFile, join(staging, "ruby.wasm"))
    writeFileSync(join(staging, "files.json"), filesJSON)
    writeFileSync(join(staging, "versions.json"), versionsJSON)
    renameSync(staging, out)
  } finally {
    rmSync(staging, {recursive:true, force:true})
  }
}
console.log(version)
