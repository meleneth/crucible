import { RubyVM } from "./vendor/ruby-wasm-wasi/vm.js"
import { consolePrinter } from "./vendor/ruby-wasm-wasi/console.js"
import { Directory, File, OpenFile, PreopenDirectory, WASI } from "./vendor/wasi/index.js"

export async function loadVM() {
  const [filesResponse, wasmResponse, versionResponse] = await Promise.all([
    fetch(new URL("./files.json", import.meta.url)), fetch(new URL("./ruby.wasm", import.meta.url)),
    fetch(new URL("./versions.json", import.meta.url))
  ])
  if (!filesResponse.ok || !wasmResponse.ok || !versionResponse.ok) throw new Error("Carbn browser assets missing")
  const files = await filesResponse.json()
  const root = new Directory(new Map())
  for (const [path, source] of Object.entries(files)) {
    const parts = path.split("/")
    if (!parts.every(part => /^[a-zA-Z0-9_.-]+$/.test(part) && part !== "." && part !== "..")) throw new Error("Invalid Ruby asset path")
    const filename = parts.pop()
    let directory = root
    for (const part of parts) {
      if (!directory.contents.has(part)) {
        const child = new Directory(new Map())
        child.parent = directory
        directory.contents.set(part, child)
      }
      directory = directory.contents.get(part)
    }
    directory.contents.set(filename, new File(new TextEncoder().encode(source)))
  }
  const module = await WebAssembly.compile(await wasmResponse.arrayBuffer())
  const wasi = new WASI([], [], [
    new OpenFile(new File([])), new OpenFile(new File([])), new OpenFile(new File([])),
    new PreopenDirectory("/", root.contents)
  ], {debug: false})
  const printer = consolePrinter()
  const {vm} = await RubyVM.instantiateModule({
    module, wasip1: wasi,
    addToImports: imports => printer.addToImports(imports),
    setMemory: memory => printer.setMemory(memory)
  })
  vm.eval('require "/bundle/setup" if File.file?("/bundle/setup.rb"); require "prism"; require "js"; require "json"')
  const expected = await versionResponse.json()
  const actual = JSON.parse(vm.eval('JSON.generate({ruby: RUBY_VERSION, prism: Prism::VERSION})').toString())
  if (actual.ruby !== expected.ruby || actual.prism !== expected.prism) {
    throw new Error("Runtime version mismatch: expected Ruby " + expected.ruby + " / Prism " + expected.prism +
      ", got Ruby " + actual.ruby + " / Prism " + actual.prism)
  }
  vm.eval('$LOAD_PATH.unshift("/lib"); require "reactivity"; require "projection"')
  return vm
}

// Pass JSON as a wrapped JS string to Ruby; do not interpolate DSL into eval.
export async function createSession() {
  const vm = await loadVM()
  const projection = vm.eval("CrucibleFrontend::Projection.new")
  const regions = JSON.parse(vm.eval("JSON.generate(%i[projection selection].to_h { |signal| [signal, CrucibleFrontend::Reactivity::GRAPH.affected([signal])] })").toString())
  return {
    regions,
    prism: vm.eval("Prism::VERSION").toString(),
    meta(payload) {
      const data = vm.wrap(JSON.stringify(payload))
      return JSON.parse(projection.call("meta_json", data.call("to_s")).toString())
    },
    preview(payload) {
      const data = vm.wrap(JSON.stringify(payload))
      return JSON.parse(projection.call("preview_json", data.call("to_s")).toString())
    }
  }
}
