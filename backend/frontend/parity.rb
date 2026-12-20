# frozen_string_literal: true
# Native Rails-side reference for the actual browser build smoke test.
require "json"
require_relative "../app/services/workbench_preview"

engine = WorkbenchPreview.new
fixture = engine.initial
sources = [
  ["empty", "", []],
  ["compact", fixture[:source], fixture[:seeds].map { |key| key.map(&:to_s) }],
  ["canonical", Crucible::Labs.rovlem_progression_source, []],
  ["unicode", "category :plants do\n display \"Herbes 🌿\"\nend\n", []],
  ["invalid", "item :", []],
  ["forbidden call", "system('echo never')", []]
]
puts JSON.generate(sources.map do |name, source, seeds|
  payload = {source: source, seeds: seeds}
  expected = begin
    {ok: true, projection: engine.preview(**payload)}
  rescue Crucible::Invalid => error
    {ok: false, error: error.message}
  end
  {name: name, payload: payload, expected: expected}
end)
