# frozen_string_literal: true
require "spec_helper"
require "crucible"

RSpec.describe Crucible do
  let(:domain) do
    Crucible.domain(:rpg) do
      semantic_type :probability, base: :decimal, minimum: 0, maximum: 1
      definition :skill do
        property :chance, :probability
      end
      definition :monster do
        property :health, :integer, minimum: 1
        relationship :skills, target: :skill, many: true
        operation :simulate, inputs: {seed: :integer}, outputs: {survival: :probability}
      end
    end
  end

  it "exports immutable, serializable contracts" do
    expect(JSON.parse(domain.to_json)["name"]).to eq("rpg")
    expect { domain.schema[:definitions].clear }.to raise_error(FrozenError)
  end

  it "validates atomic changes and reverse references" do
    empty = Crucible::Workspace.new(domain)
    records = {[:skill, :fire] => {chance: 0.5}, [:monster, :troll] => {health: 100, skills: [:fire]}}
    workspace = empty.transaction(records)
    expect(workspace.references_to(:skill, :fire)).to eq([{source: [:monster, :troll], field: :skills}])
    expect { workspace.transaction({[:skill, :fire] => nil}) }.to raise_error(Crucible::Invalid)
    expect { workspace.transaction({[:skill, :fire] => {chance: 2}}) }.to raise_error(Crucible::Invalid)
    expect(empty.records).to be_empty
    expect(workspace.records.size).to eq(2)
  end

  it "reuses semantic affordances across unrelated domains" do
    other = Crucible.domain(:space) do
      semantic_type :probability, base: :decimal, minimum: 0, maximum: 1
      definition(:ship) { property :jam_chance, :probability }
    end
    registry = Crucible::Affordances.new.register(:slider, semantic: :probability, provides: [:edit])
    expect(registry.resolve(domain, domain.definition(:skill)[:properties][:chance])).to eq([:slider])
    expect(registry.resolve(other, other.definition(:ship)[:properties][:jam_chance])).to eq([:slider])
  end

  it "rejects unknown targets and cyclic types" do
    expect do
      Crucible.domain(:bad) { definition(:a) { relationship :b, target: :missing } }
    end.to raise_error(Crucible::Invalid)
    expect do
      Crucible.domain(:bad) { semantic_type :a, base: :b; semantic_type :b, base: :a }
    end.to raise_error(Crucible::Invalid)
  end
end
