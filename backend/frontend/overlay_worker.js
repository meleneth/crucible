import { RubyVM } from "./vendor/ruby-wasm-wasi/vm.js"
import { consolePrinter } from "./vendor/ruby-wasm-wasi/console.js"
import { Directory, File, OpenFile, PreopenDirectory, WASI } from "./vendor/wasi/index.js"

const encode = text => {
  const bytes = new TextEncoder().encode(text)
  let binary = ""
  for (let offset = 0; offset < bytes.length; offset += 8192) binary += String.fromCharCode(...bytes.subarray(offset, offset + 8192))
  return btoa(binary)
}
const partPattern = /^[a-zA-Z0-9_.+@ -]{1,200}$/
function mount(files) {
  const root = new Directory(new Map())
  let total = 0
  const entries = Object.entries(files)
  if (entries.length > 12000) throw new Error("Too many overlay files")
  for (const [name, source] of entries) {
    const parts = ["project", "gems", ...name.split("/")]
    if (!parts.every(part => partPattern.test(part) && part !== "." && part !== "..") || !["gems", "specifications"].includes(parts[2])) throw new Error("Unsafe overlay path")
    if (typeof source !== "string" || source.length > 16 * 1024 * 1024) throw new Error("Invalid overlay file")
    const bytes = Uint8Array.from(atob(source), character => character.charCodeAt(0))
    total += bytes.length
    if (total > 12 * 1024 * 1024) throw new Error("Overlay exceeds byte limit")
    const filename = parts.pop()
    let directory = root
    for (const part of parts) {
      if (!directory.contents.has(part)) {
        const child = new Directory(new Map()); child.parent = directory; directory.contents.set(part, child)
      }
      directory = directory.contents.get(part)
      if (!(directory instanceof Directory)) throw new Error("Overlay path collision")
    }
    if (directory.contents.has(filename)) throw new Error("Overlay path collision")
    directory.contents.set(filename, new File(bytes))
  }
  return root
}

export async function createGuest(wasm, overlay) {
  if (overlay.format !== 1 || !overlay.files || !Array.isArray(overlay.resolved) || !Array.isArray(overlay.manifest)) throw new Error("Invalid overlay")
  const root = mount(overlay.files)
  const wasi = new WASI([], [], [
    new OpenFile(new File([])), new OpenFile(new File([])), new OpenFile(new File([])),
    new PreopenDirectory("/", root.contents)
  ], {debug: false})
  const printer = consolePrinter()
  const {vm} = await RubyVM.instantiateModule({
    module: await WebAssembly.compile(wasm), wasip1: wasi,
    addToImports: imports => printer.addToImports(imports),
    setMemory: memory => printer.setMemory(memory)
  })
  if (vm.eval("RUBY_VERSION").toString() !== overlay.ruby) throw new Error("Overlay Ruby version mismatch")
  // Only literal base64 transport is interpolated. External code executes
  // intentionally inside this guest, never the trusted projection worker.
  vm.eval(`require "rubygems"; require "json"; require "base64"; require "stringio"
    Gem.use_paths("/project/gems", ["/project/gems"])
    module CrucibleGuest
      def self.configure(encoded)
        config = JSON.parse(Base64.strict_decode64(encoded))
        config.fetch("resolved").each { |spec| gem spec.fetch("name"), "= #{spec.fetch("version")}" }
        config.fetch("manifest").each do |dependency|
          entry = dependency.fetch("require")
          require entry unless entry.empty?
        end
        true
      end
      def self.run(encoded)
        output = StringIO.new
        previous = $stdout
        $stdout = output
        begin
          result = TOPLEVEL_BINDING.eval(Base64.strict_decode64(encoded).force_encoding("UTF-8"), "project.dsl.rb", 1)
          svg = result.respond_to?(:svg) ? result.svg : (result if result.is_a?(String) && result.lstrip.start_with?("<svg"))
          artifact = nil
          if svg
            raise ArgumentError, "SVG result must be a string" unless svg.is_a?(String)
            raise ArgumentError, "SVG result exceeds 2 MiB" if svg.bytesize > 2 * 1024 * 1024
            artifact = {type: "image/svg+xml", data: svg}
          end
          response = {ok: true, output: output.string.byteslice(0, 16000).scrub,
            result: artifact ? "SVG rendered" : result.inspect.byteslice(0, 16000).scrub}
          response[:artifact] = artifact if artifact
          JSON.generate(response)
        rescue Exception => error
          JSON.generate({ok: false, output: output.string.byteslice(0, 16000).scrub, error: "#{error.class}: #{error.message}".byteslice(0, 4000).scrub})
        ensure
          $stdout = previous
        end
      end
    end`)
  vm.eval(`CrucibleGuest.configure("${encode(JSON.stringify({resolved: overlay.resolved, manifest: overlay.manifest}))}")`)
  return {
    run(source) {
      if (typeof source !== "string" || new TextEncoder().encode(source).length > 64 * 1024) throw new Error("Project source exceeds limit")
      return JSON.parse(vm.eval(`CrucibleGuest.run("${encode(source)}")`).toString())
    }
  }
}

if (typeof self !== "undefined" && typeof self.postMessage === "function") {
  let guest
  self.onmessage = async ({data}) => {
    try {
      if (data.type === "initialize" && !guest) {
        guest = await createGuest(data.wasm, data.overlay)
        self.postMessage({type: "ready"})
      } else if (data.type === "run" && guest) {
        self.postMessage({type: "result", result: guest.run(data.source)})
      }
    } catch (error) {
      self.postMessage({type: "failure", error: String(error?.message || error).slice(0, 4000)})
    }
  }
}
