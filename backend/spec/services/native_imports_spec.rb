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
end
