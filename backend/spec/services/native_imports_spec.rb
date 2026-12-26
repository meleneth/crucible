# frozen_string_literal: true

require "rails_helper"

RSpec.describe "native design projects" do
  it "seeds native projects without overwriting existing project revisions" do
    project = ProjectWorkspace.create!(name: "Existing", starter: "skills")
    revision = project.head_revision.id
    ProjectWorkspace.seed_native_imports!
    expect(project.reload.head_revision.id).to eq(revision)
    before = Project.where(lab: Crucible::Labs::NATIVE_IMPORTS.keys).pluck(:id).sort
    expect(before.size).to be >= 4
    ProjectWorkspace.seed_native_imports!
    expect(Project.where(lab: Crucible::Labs::NATIVE_IMPORTS.keys).pluck(:id).sort).to eq(before)
  end

  it "persists native source edits through the same revision service" do
    project = ProjectWorkspace.create!(name: "Vectorburn balance test", starter: "vectorburn_weapons")
    revision = project.head_revision
    service = ProjectWorkspace.new(project)
    expect(service.load[:native_import][:partial]).to be(true)
    changed = service.edit(operation: {kind: "property", id: ["hostile", "Missile"], field: "speed", value: "9.5"},
      source_revision: revision.source_digest, expected_revision_id: revision.id)
    expect(changed[:source]).to include("speed: 9.5")
    expect(changed[:source]).to include("count: ->(rank, power) { rank >= 3 ? 2 : 1 }")
    expect(project.revisions.count).to eq(2)
  end
  it "persists a formula edit and recomputes its samples" do
    project = ProjectWorkspace.create!(name: "Formula", starter: "vectorburn_weapons")
    revision = project.head_revision
    changed = ProjectWorkspace.new(project).edit(operation: {
      kind: "native_field", id: ["friendly", "Missile"], field: "damage", path: [],
      value: "->(rank, power) { 12.0 + power * 5 }"
    }, source_revision: revision.source_digest, expected_revision_id: revision.id)
    formula = changed[:native_import][:fields].find { |field| field[:id] == [:friendly, :Missile] && field[:field] == :damage }
    expect(formula[:points].map { |point| point[:value] }).to eq([12.0, 17.0, 22.0, 27.0])
    expect(project.revisions.count).to eq(2)
  end

end
