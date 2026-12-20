import { RubyVM } from "./vendor/ruby-wasm-wasi/vm.js"
import { consolePrinter } from "./vendor/ruby-wasm-wasi/console.js"
import { Directory, File, OpenFile, PreopenDirectory, WASI } from "./vendor/wasi/index.js"

let vmPromise
async function loadVM() {
  const [filesResponse, wasmResponse] = await Promise.all([
    fetch(new URL("./files.json", import.meta.url)), fetch(new URL("./ruby.wasm", import.meta.url))
  ])
  if (!filesResponse.ok || !wasmResponse.ok) throw new Error("Carbn browser assets missing")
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
  vm.eval('$LOAD_PATH.unshift("/lib"); require "/reactivity"')
  return vm
}

export async function boot() {
  vmPromise ||= loadVM()
  const vm = await vmPromise
  vm.eval("$crucible_reactivity = CrucibleFrontend::Reactivity.new")
  return {
    invalidate(signal) {
      if (signal !== "projection" && signal !== "selection") throw new Error("Unknown frontend signal")
      // Only fixed application signals cross the VM; never execute authored DSL.
      return JSON.parse(vm.eval(signal === "projection" ?
        "$crucible_reactivity.invalidate(:projection)" : "$crucible_reactivity.invalidate(:selection)").toString())
    }
  }
}
