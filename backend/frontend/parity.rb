# frozen_string_literal: true
# Native Rails-side reference for the actual browser build smoke test.
require "json"
require_relative "../app/services/workbench_preview"

engine = WorkbenchPreview.new
fixture = engine.initial
multi = fixture[:meta_source].sub("workbench :rovlem_progression do", "workbench :rovlem_progression do\n  view :summary, projection: :production do\n    audit_panel :gates\n  end")
sources = [
  ["empty", "", []],
  ["compact", fixture[:source], fixture[:seeds].map { |key| key.map(&:to_s) }],
  ["canonical", Crucible::Labs.rovlem_progression_source, []],
  ["unicode", "category :plants do\n display \"Herbes 🌿\"\nend\n", []],
  ["invalid", "item :", []],
  ["forbidden call", "system('echo never')", []],
  ["custom contract", "", [], Crucible::Labs.custom_meta_source],
  ["multiple views", fixture[:source], [], multi],
  ["fairlanes contract", "", [], Crucible::Labs.fairlanes_meta_source],
  ["invalid contract", "", [], "system('echo never')"]
]
puts JSON.generate(sources.map do |name, source, seeds, meta_source|
  payload = {source: source, seeds: seeds, meta_source: meta_source || fixture[:meta_source]}
  expected = begin
    {ok: true, projection: WorkbenchPreview.new(meta_source: payload.fetch(:meta_source)).preview(source: source, seeds: seeds)}
  rescue Crucible::Invalid => error
    {ok: false, error: error.message}
  end
  {name: name, payload: payload, expected: expected}
end)
