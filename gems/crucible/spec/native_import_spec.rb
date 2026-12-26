# frozen_string_literal: true

require "spec_helper"
require "crucible"
require "crucible/source"

RSpec.describe "native Ruby DSL import" do
  def load_import(name)
    files = Crucible::Labs.native_import(name)
    contract = Crucible::MetaSource.new(files.fetch(:meta_source))
    [contract, Crucible::Source.new(contract.domain, files.fetch(:source), grammar: contract.grammar)]
  end

  it "compiles each pinned native source and project-specific workbench without executing Ruby" do
    Crucible::Labs::NATIVE_IMPORTS.each_key do |starter|
      contract, document = load_import(starter)
      expect(document.native?).to be(true)
      expect(document.native_report[:editable_literals]).to be > 0
      expect(contract.workbench.snapshot(document, catalog: true)[:views][:design][:inspectors]).not_to be_empty
      expect(Crucible::MetaDocument.new(contract.source).snapshot[:language][:contexts][:grammar][:declarations]).to have_key(:native_record)
    end
  end

  it "preserves real Fairlanes keyword syntax, unmodeled hashes, loops and comments" do
    _, document = load_import("fairlanes_content")
    key = [:skill, :thump]
    expect(document.workspace.records[key][:learn_chance_percent]).to eq(20)
    edited = document.set_field(key, :learn_chance_percent, 21)
    from, to = document.field_range(key, :learn_chance_percent)
    expected = document.source.b.dup
    expected[from...to] = "21"
    expect(edited.source.b).to eq(expected)
    expect(edited.workspace.records[key][:learn_chance_percent]).to eq(21)
    expect(edited.source).to include("weapon_weights = {")
    expect { document.rename(key, :hammer) }.to raise_error(Crucible::Invalid)
    expect { document.set_field(key, :display, "Thump") }.to raise_error(Crucible::Invalid)
    expect { document.edit(remove: [key]) }.to raise_error(Crucible::Invalid)
  end

  it "projects Vectorburn's nested enemy blocks and anonymous sections" do
    _, document = load_import("vectorburn_level")
    expect(document.workspace.records[[:enemy, :sentinel]][:health]).to eq(8)
    expect(document.workspace.records[[:section, :section_1]][:from]).to eq(-20)
    edited = document.set_field([:enemy, :sentinel], :health, 9)
    expect(edited.source).to include("shields 8\n    health 9")
    expect(edited.source).to include("while seconds < 586")
  end

  it "keeps dynamic weapon rank formulas opaque while editing scalar profile fields" do
    _, document = load_import("vectorburn_weapons")
    key = [:friendly, :Missile]
    expect(document.workspace.records[key][:speed]).to eq(19.0)
    expect(document.workspace.records[key]).not_to have_key(:damage)
    expect(document.native_report[:opaque_fields]).to include(a_hash_including(id: key, field: :damage))
    expect(document.field_modes(key, :damage)).to eq(writable: false, removable: false)
    expect { document.set_field(key, :damage, 50) }.to raise_error(Crucible::Invalid)
    edited = document.set_field(key, :speed, 20.0)
    expect(edited.source).to include("speed: 20.0")
    expect(edited.source).to include("damage: ->(rank, power) { 12.0+(4.0*power) }")
  end

  it "does not execute arbitrary Ruby or descend into unconfigured code" do
    contract, document = load_import("fairlanes_content")
    source = document.source + "\nraise 'must never execute'\n3.times { skill :not_static, learn_chance_percent: 20 }\n"
    parsed = Crucible::Source.new(contract.domain, source, grammar: contract.grammar)
    expect(parsed.workspace.records).to eq(document.workspace.records)
    expect(parsed.source).to eq(source)
  end

  it "leaves the canonical DSL's closed grammar intact" do
    contract = Crucible::MetaSource.new(Crucible::Labs.rovlem_skills_meta_source)
    expect { Crucible::Source.new(contract.domain, "raise 'no'", grammar: contract.grammar) }
      .to raise_error(Crucible::Invalid)
  end
end
