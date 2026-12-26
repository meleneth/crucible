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

  it "samples and safely edits weapon rank formulas without evaluating Ruby" do
    _, document = load_import("vectorburn_weapons")
    key = [:friendly, :Missile]
    expect(document.workspace.records[key][:speed]).to eq(19.0)
    expect(document.workspace.records[key]).not_to have_key(:damage)
    formula = document.native_report[:fields].find { |field| field[:id] == key && field[:field] == :damage }
    expect(formula[:points].map { |point| point[:value] }).to eq([12.0, 16.0, 20.0, 24.0])
    updated = document.edit_native_field(key, :damage, path: [], input: "->(rank, power) { 10.0 + power * 2 }")
    expect(updated.native_report[:fields].find { |field| field[:id] == key && field[:field] == :damage }[:points].map { |point| point[:value] }).to eq([10.0, 12.0, 14.0, 16.0])
    expect { document.edit_native_field(key, :damage, path: [], input: "->(rank, power) { system('false') }") }.to raise_error(Crucible::Invalid)
    expect { document.edit_native_field(key, :damage, path: [], input: "1", expected_revision: "old") }.to raise_error(Crucible::Invalid)
    expect(document.field_modes(key, :damage)).to eq(writable: false, removable: false)
    expect { document.set_field(key, :damage, 50) }.to raise_error(Crucible::Invalid)
    edited = document.set_field(key, :speed, 20.0)
    expect(edited.source).to include("speed: 20.0")
    expect(edited.source).to include("damage: ->(rank, power) { 12.0+(4.0*power) }")
  end

  it "edits nested recipe leaves and collections while preserving surrounding native source" do
    _, document = load_import("fairlanes_content")
    key = [:recipe, :healing_potion]
    edited = document.edit_native_field(key, :inputs, path: [0], input: "3")
    expect(edited.source).to eq(document.source.sub("inputs: {woodland_herb: 2}", "inputs: {woodland_herb: 3}"))
    replaced = document.edit_native_field(key, :inputs, path: [], input: "{woodland_herb: 4, plains_bloom: 1}")
    expect(replaced.source).to include("inputs: {woodland_herb: 4, plains_bloom: 1}")
    expect { document.edit_native_field(key, :inputs, path: [], input: "{woodland_herb: system('false')}") }.to raise_error(Crucible::Invalid)
    words = document.edit_native_field([:monster, :field_mouse], :known_skills, path: [0], input: "bump")
    expect(words.source).to eq(document.source.sub("known_skills: %i[thump]", "known_skills: %i[bump]"))
  end

  it "projects authored weights, stat curves, dialogue edges and relative flight paths" do
    _, content = load_import("fairlanes_content")
    weights = content.native_report[:fields].find { |field| field[:id] == [:equipment_profile, :origin_woodland_tower] && field[:field] == :kinds }[:visual]
    expect(weights[:total]).to eq(95)
    expect(weights[:rows].sum { |row| row[:fraction] }).to be_within(0.00001).of(1)
    curve = content.native_report[:analyses].find { |analysis| analysis[:id] == [:skill_scaling, :thump] }
    expect(curve[:points]).to include({x: 40, y: 41}, {x: 100, y: 41})
    _, story = load_import("fairlanes_story")
    dialogue = story.native_report[:fields].find { |field| field[:id] == [:dialogue, :angry_fellow] }[:visual]
    expect(dialogue[:edges]).to include(a_hash_including(source: :greeting, target: :joined, external: false),
      a_hash_including(source: :greeting, target: :exit, external: true))
    _, level = load_import("vectorburn_level")
    path = level.native_report[:fields].find { |field| field[:id] == [:flight_path, :serpentine] }[:visual]
    expect(path[:seconds]).to eq(9)
    expect(path[:segments].last[:points].last).to eq([-25.0, 0.0])
    timeline = level.native_report[:analyses].find { |analysis| analysis[:name] == :authored_encounters }
    expect(timeline[:rows]).to include(a_hash_including(start: 3, label: :bulwark))
    expect(timeline[:rows].size).to eq(8)
  end

  it "does not execute arbitrary Ruby or descend into unconfigured code" do
    contract, document = load_import("fairlanes_content")
    source = document.source + "\nraise 'must never execute'\n3.times { skill :not_static, learn_chance_percent: 20 }\n"
    parsed = Crucible::Source.new(contract.domain, source, grammar: contract.grammar)
    expect(parsed.workspace.records).to eq(document.workspace.records)
    expect(parsed.source).to eq(source)
  end

  it "edits Abstract Motifs ranges and whitelisted radial arguments without evaluating them" do
    contract, document = load_import("abstract_motifs")
    expect(document.workspace.records[[:canvas, :canvas]][:width]).to eq(1408)
    expect(document.workspace.records[[:rays, :rays_1]][:count]).to eq(27)
    changed = document.edit_native_field([:rays, :rays_1], :from, path: [1, 0], input: "0.03")
    expect(changed.source).to eq(document.source.sub("radial(:fringe, 0.02..0.14)", "radial(:fringe, 0.03..0.14)"))
    scaled = document.edit_native_field([:colony, :colony_1], :scale, path: [0], input: "0.75")
    expect(scaled.source).to eq(document.source.sub("scale: 0.73..0.85", "scale: 0.75..0.85"))
    source = document.source + "\n3.times { Ornament.canvas(1, 1) { motif(:unconfigured) {} } }\n"
    projected = Crucible::Source.new(contract.domain, source, grammar: contract.grammar)
    expect(projected.workspace.records).to eq(document.workspace.records)
  end

  it "leaves the canonical DSL's closed grammar intact" do
    contract = Crucible::MetaSource.new(Crucible::Labs.rovlem_skills_meta_source)
    expect { Crucible::Source.new(contract.domain, "raise 'no'", grammar: contract.grammar) }
      .to raise_error(Crucible::Invalid)
  end
end
