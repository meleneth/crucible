# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Rovlem skill progression starter" do
  it "persists a validated source and contract and edits a level gate" do
    project = ProjectWorkspace.create!(name: "Skills", starter: "skills")
    revision = project.head_revision
    expect(revision.source).to include("requires :smithing, level: 40")
    expect(revision.meta_source).to include("keyword :level")
    workspace = ProjectWorkspace.new(project)
    envelope = workspace.load
    expect(envelope[:definitions].map { |definition| definition[:name] }).to include(:skill, :action)
    graph = envelope[:snapshot][:views][:progression][:panels].values.find { |panel| panel[:kind] == :dependency_graph }
    expect(graph).not_to be_nil
    contract = Crucible::MetaSource.new(revision.meta_source)
    doc = Crucible::Source.new(contract.domain, revision.source, grammar: contract.grammar)
    edge = doc.workspace.dependency_graph(:progression).edges.find_index do |entry|
      entry[:source] == [:skill, :smithing] && entry[:target] == [:action, :smelt_iron]
    end
    updated = workspace.edit(operation: {kind: "attribute", view: "progression", edge: edge, attribute: "level", value: "42"},
      source_revision: revision.source_digest, expected_revision_id: revision.id)
    expect(updated[:source]).to include("requires :smithing, level: 42")
    expect(project.revisions.count).to eq(2)
  end

  it "replaces every previous project and revision with the example during the reset migration" do
    require Rails.root.join("db/migrate/20261226001000_reset_projects_and_seed_skill_progression").to_s
    old = ProjectWorkspace.create!(name: "Old", starter: "empty")
    old_revision = old.head_revision.id
    ResetProjectsAndSeedSkillProgression.new.up
    expect(Project.exists?(old.id)).to be(false)
    expect(ProjectRevision.exists?(old_revision)).to be(false)
    expect(Project.count).to eq(1)
    expect(ProjectRevision.count).to eq(1)
    project = Project.first
    expect(project.name).to eq("Rovlem skill progression")
    expect(ProjectWorkspace.new(project).load[:source]).to include("requires :smithing, level: 40")
  end
end
