# frozen_string_literal: true
require "spec_helper"
require "crucible"
require "crucible/source"

RSpec.describe Crucible::Source, "member editor contracts" do
  let(:domain) { Crucible::Labs.rovlem_progression }
  let(:grammar) { Crucible::Labs.rovlem_progression_grammar(domain) }
  let(:source) { described_class.new(domain, Crucible::Labs.rovlem_compact_source, grammar: grammar) }
  let(:smelt) { [:action, :smelt] }

  it "exposes authored edit mode, typed candidates, members and value descriptors" do
    editor = source.member_editor(smelt, :inputs)
    expect(editor).to include(field: :inputs, mode: :compact)
    expect(editor[:candidates]).to include(a_hash_including(id: [:item, :tin]))
    expect(editor[:members]).to include(target: [:item, :ore], attributes: {quantity: 2})
    expect(editor[:attributes][:quantity]).to include(base: :integer, minimum: 1, required: true)
    expect(editor[:tokens]).to eq([{name: :consumes, attributes: [:quantity]}])
  end

  it "applies the same member sequence to canonical and compact source" do
    canonical = described_class.new(domain, Crucible::Labs.rovlem_progression_source, grammar: grammar)
    members = [1, {insert: {target: :tin, attributes: {quantity: 2}}}]
    expect(canonical.member_editor(smelt, :inputs)[:mode]).to eq(:literal)
    a = source.replace_members(smelt, :inputs, members: members)
    b = canonical.replace_members(smelt, :inputs, members: members)
    expect(a.workspace.records[smelt][:inputs]).to eq(b.workspace.records[smelt][:inputs])
    expect(a.source).to include("consumes :tin, 2")
    expect { canonical.replace_members(smelt, :inputs, members: [0, 0]) }.to raise_error(Crucible::Invalid)
  end

  it "describes absent compact collections and refuses ambiguous shared source lines" do
    expect(source.member_editor(smelt, :unlocks)[:mode]).to eq(:compact)
    shared = described_class.new(domain, source.source.sub("  consumes :coal, 1\n  requires", "  consumes :coal, 1; requires"), grammar: grammar)
    expect(shared.member_editor(smelt, :inputs)[:mode]).to eq(:unavailable)
    expect { shared.replace_members(smelt, :inputs, members: [1, 0]) }.to raise_error(Crucible::Invalid)
  end
end
