import test from "node:test"
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { createHash } from "node:crypto"

const read = path => readFileSync(new URL(path, import.meta.url), "utf8")

test("uses the pinned RetroUI Rails theme rather than a local color palette", () => {
  const theme = read("../../app/assets/tailwind/retro_ui/theme.css")
  const app = read("../../app/assets/tailwind/application.css")
  const widgets = read("../../app/assets/tailwind/retro_ui/widgets.css")
  const workbench = read("../../app/assets/stylesheets/application.css")
  assert.equal(createHash("sha256").update(theme).digest("hex"), "99bd49aa59f8ea615df8843593ff91f23a8669a1075270cc4f11462f757e0785")
  assert.match(app, /@import "\.\/retro_ui\/theme\.css"/)
  assert.match(app, /@import "\.\/retro_ui\/widgets\.css"/)
  for (const token of ["background", "foreground", "card", "primary", "secondary", "accent", "destructive", "border"]) {
    assert.match(theme, new RegExp("--" + token + ":"))
    assert.match(app, new RegExp("--color-" + token + ": hsl\\(var\\(--" + token + "\\)\\)"))
  }
  assert.match(widgets, /\.cw-panel/)
  assert.match(widgets, /shadow-md/)
  assert.doesNotMatch(workbench, /#[0-9a-f]{3,8}\b/i)
})
