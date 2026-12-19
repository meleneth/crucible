import test from "node:test"
import assert from "node:assert/strict"
import { readFileSync, existsSync } from "node:fs"

const read = path => readFileSync(new URL(path, import.meta.url), "utf8")

test("Tailwind imports the installed RetroUI theme and scans the gem components", () => {
  const app = read("../../app/assets/tailwind/application.css")
  const task = read("../../lib/tasks/retro_ui.rake")
  const workbench = read("../../app/assets/stylesheets/application.css")
  assert.match(app, /@import "\.\/retro_ui\/generated\.css"/)
  assert.match(task, /Gem.loaded_specs.fetch\("retroui-rails"\)/)
  assert.match(task, /app\/components\/retro_ui\/rails/)
  assert.match(task, /app\/assets\/stylesheets\/retro_ui\/rails\/theme.css/)
  assert.match(task, /@source/)
  assert.match(task, /tailwindcss:build/)
  assert.match(task, /tailwindcss:watch/)
  assert.equal(existsSync(new URL("../../app/assets/tailwind/retro_ui/widgets.css", import.meta.url)), false)
  assert.doesNotMatch(workbench, /#[0-9a-f]{3,8}\b/i)
})

test("dynamic workbench controls use actual server-rendered component templates", () => {
  const templates = read("../../app/views/workbenches/_widget_templates.html.erb")
  const view = read("../../app/javascript/workbench_view.js")
  for (const component of ["Button", "Input", "Select", "Label", "Badge", "Table", "TableHeader", "TableBody", "TableRow", "TableHead", "TableCell"]) {
    assert.ok(templates.includes("RetroUI::Rails::" + component + "Component.new"))
  }
  for (const name of ["link", "button", "primary", "danger", "input", "select", "label", "good", "warning", "table"]) {
    assert.ok(templates.includes('data-workbench-widget="' + name + '"'))
  }
  assert.match(view, /cloneNode\(false\)/)
  assert.doesNotMatch(view, /html\("(button|input|select|label|table|thead|tbody|tr|th|td)"/)
})
