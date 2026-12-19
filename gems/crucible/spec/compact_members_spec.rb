# frozen_string_literal: true
require "spec_helper"
require "crucible"
require "crucible/source"

RSpec.describe Crucible::Source, "compact member transactions" do
  let(:domain) { Crucible::Labs.rovlem_progression }
  let(:grammar) { Crucible::Labs.rovlem_progression_grammar(domain) }
  let(:text) { Crucible::Labs.rovlem_compact_source }
  let(:document) { described_class.new(domain, text, grammar: grammar) }
  let(:smelt) { [:action, :smelt] }

  it "moves complete member lines with their owned inline comments" do
    updated = document.edit_members(smelt, :inputs, members: [1, 0])
    expect(updated.source).to eq(text.sub(
      "  consumes :ore, 2 # ore required per smelt\n  consumes :coal, 1\n",
      "  consumes :coal, 1\n  consumes :ore, 2 # ore required per smelt\n"))
    expect(updated.workspace.records[smelt][:inputs].map { |e| e[:target] }).to eq([:coal, :ore])
    address = updated.member_address(smelt, :inputs, [:item, :ore], :attributes, :quantity)
    expect(address).to eq([smelt, :inputs, 1, :attributes, :quantity])
    expect(updated.edit({address => 3}).source).to include("consumes :ore, 3 # ore required per smelt")
    expect(document.source).to eq(text)
  end

  it "inserts, removes and reorders in a single validated candidate" do
    updated = document.edit_members(smelt, :inputs, members: [
      1, {insert: {target: :ore, attributes: {quantity: 6}}},
      {insert: {target: :tin, attributes: {quantity: 1}}}
    ])
    expect(updated.workspace.records[smelt][:inputs]).to eq([
      {target: :coal, attributes: {quantity: 1}},
      {target: :ore, attributes: {quantity: 6}},
      {target: :tin, attributes: {quantity: 1}}
    ])
    expect(updated.source).to include("consumes :tin, 1\n")
    expect(updated.source).not_to include("# ore required per smelt")
    expect(updated.workspace.dependency_graph(:production).upstream([:item, :iron])).to include([:item, :tin])
    expect { updated.edit_members(smelt, :inputs, members: [0], expected_revision: document.revision) }
      .to raise_error(Crucible::Invalid)
  end

  it "preserves omitted versus explicitly empty alternative groups" do
    empty = document.edit_members(smelt, :alternatives, members: [])
    expect(empty.source).to include("  alternatives []\n")
    expect(empty.workspace.records[smelt][:alternatives]).to eq([])
    expect(empty.workspace.dependency_graph(:production).groups[smelt]).to include(
      a_hash_including(field: :alternatives, match: :any, targets: []))
    restored = empty.edit_members(smelt, :alternatives, members: [{insert: :forge}])
    expect(restored.source).to include("  either :forge\n")
    expect(restored.workspace.records[smelt][:alternatives]).to eq([:forge])
  end

  it "inserts into absent fields before a standalone closing line" do
    updated = document.edit_members(smelt, :unlocks, members: [{insert: :forge}])
    expect(updated.source).to eq(text.sub("  produces :iron, 1\nend", "  produces :iron, 1\n  unlock :forge\nend"))
    expect(updated.workspace.records[smelt][:unlocks]).to eq([:forge])
  end

  it "leaves standalone comments and other fields untouched when moving interleaved members" do
    interleaved = text.sub("  consumes :coal, 1\n  requires :smithing_20\n",
      "  # retain this comment\n  requires :smithing_20\n  consumes :coal, 1\n")
    original = described_class.new(domain, interleaved, grammar: grammar)
    swapped = original.edit_members(smelt, :inputs, members: [1, 0])
    expect(swapped.source).to include("consumes :coal, 1\n  # retain this comment\n  requires :smithing_20\n  consumes :ore, 2 # ore required per smelt")
  end

  it "rejects stale, duplicated, missing, invalid and ambiguous edits atomically" do
    expect { document.edit_members(smelt, :inputs, members: [0, 0]) }.to raise_error(Crucible::Invalid)
    expect { document.edit_members(smelt, :inputs, members: [-1]) }.to raise_error(Crucible::Invalid)
    expect { document.edit_members(smelt, :inputs, members: [{insert: {target: :missing, attributes: {quantity: 1}}}]) }
      .to raise_error(Crucible::Invalid)
    expect { document.edit_members(smelt, :inputs, members: [{insert: {target: :ore, attributes: {quantity: 0}}}]) }
      .to raise_error(Crucible::Invalid)
    expect { document.edit_members(smelt, :inputs, members: [0], expected_revision: "stale") }
      .to raise_error(Crucible::Invalid)
    shared = described_class.new(domain, text.sub("  consumes :coal, 1\n  requires", "  consumes :coal, 1; requires"), grammar: grammar)
    expect { shared.edit_members(smelt, :inputs, members: [1, 0]) }.to raise_error(Crucible::Invalid)
    expect(document.source).to eq(text)
  end

  it "preserves CRLF and UTF-8 source trivia" do
    original = described_class.new(domain, text.sub("ore required per smelt", "minerai – required").gsub("\n", "\r\n"), grammar: grammar)
    updated = original.edit_members(smelt, :inputs, members: [1, 0, {insert: {target: :tin, attributes: {quantity: 1}}}])
    expect(updated.source).to include("  consumes :coal, 1\r\n  consumes :ore, 2 # minerai – required\r\n  consumes :tin, 1\r\n")
    expect(updated.source.gsub("\r\n", "")).not_to include("\n")
    expect(updated.source.encoding).to eq(original.source.encoding)
  end
end
