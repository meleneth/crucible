# frozen_string_literal: true

require "spec_helper"
require "crucible"
require "crucible/source"

RSpec.describe "keyword compact relationship entries" do
  let(:meta) { Crucible::Labs.rovlem_skills_meta_source }
  let(:contract) { Crucible::MetaSource.new(meta) }
  let(:source) { Crucible::Labs.rovlem_skills_source }
  let(:action) { [:action, :smelt_iron] }

  def parse(text)
    Crucible::Source.new(contract.domain, text, grammar: contract.grammar)
  end

  it "compiles the authored grammar and exposes its keyword in the meta editor" do
    expect(contract.grammar.resolve(:action, :requires)).to include(
      paths: [[:target]], keywords: [:level], attributed: true)
    entry = Crucible::MetaLanguage.catalog[:contexts][:entry][:declarations][:keyword]
    expect(entry[:positional]).to include(a_hash_including(token: :name, format: :symbol, required: true))
    expect(Crucible::MetaDocument.new(meta).snapshot[:language][:contexts][:entry][:declarations]).to have_key(:keyword)
  end

  it "projects repeated requirements as typed edges with level attributes" do
    document = parse(source)
    expect(document.workspace.records[action][:requirements]).to eq([
      {target: :smithing, attributes: {level: 40}},
      {target: :mining, attributes: {level: 30}}
    ])
    edges = document.workspace.dependency_graph(:progression).incoming(action)
    expect(edges).to include(a_hash_including(source: [:skill, :smithing], role: :requires,
      attributes: {level: 40}, address: [action, :requirements, 0]))
    expect(document.member_editor(action, :requirements)[:tokens]).to eq([{name: :requires, attributes: [:level]}])
    snapshot = contract.workbench.snapshot(document, catalog: true)
    expect(snapshot[:views][:progression][:queries]).to have_key(:action_rates)
  end

  it "edits literal values and references without replacing keyword spelling or comments" do
    text = source.sub("requires :smithing, level: 40", "requires :smithing, level: 40 # gate")
    document = parse(text)
    changed = document.edit({[action, :requirements, 0, :attributes, :level] => 42})
    expect(changed.source).to eq(text.sub("level: 40 # gate", "level: 42 # gate"))
    renamed = changed.rename([:skill, :smithing], :metalworking)
    expect(renamed.source).to include("requires :metalworking, level: 42 # gate")
    expect(renamed.source).to include("skill :metalworking")
  end

  it "reorders, inserts, removes and restores compact calls" do
    document = parse(source)
    changed = document.edit_members(action, :requirements, members: [
      1, {insert: {target: :smithing, attributes: {level: 45}}}
    ])
    expect(changed.source).to include("requires :mining, level: 30\n  requires :smithing, level: 45")
    empty = changed.edit_members(action, :requirements, members: [])
    expect(empty.source).to include("requirements []")
    restored = empty.edit_members(action, :requirements, members: [
      {insert: {target: :smithing, attributes: {level: 40}}}
    ])
    expect(restored.source).to include("requires :smithing, level: 40")
  end

  it "rejects missing, duplicate, unknown, dynamic and invalid keywords" do
    [
      "requires :smithing",
      "requires :smithing, 40",
      "requires :smithing, rank: 40",
      "requires :smithing, level: 40, level: 50",
      "requires :smithing, **{level: 40}",
      "requires :smithing, level: 20 + 20",
      "requires :smithing, level: 0",
      "requires :smithing, level: 4.5",
      "requires :missing, level: 40"
    ].each do |call|
      expect { parse(source.sub("requires :smithing, level: 40", call)) }.to raise_error(Crucible::Invalid)
    end
  end

  it "rejects ambiguous keyword bindings at grammar compile time" do
    [
      "keyword :unknown",
      "attribute :level\n      keyword :level",
      "keyword :level\n      keyword :level"
    ].each do |declaration|
      expect { Crucible::MetaSource.new(meta.sub("keyword :level", declaration)) }.to raise_error(Crucible::Invalid)
    end
  end

  it "supports mixed positional and optional keyword attributes generically" do
    domain = Crucible.domain(:example) do
      definition(:item) { property :display, :string }
      definition :recipe do
        relationship :inputs, target: :item, many: true,
          attributes: {quantity: :integer, chance: {type: :decimal, required: false}}
      end
    end
    grammar = Crucible.grammar(domain) do
      declaration :recipe do
        entry :uses, into: :inputs do
          target
          attribute :quantity
          keyword :chance
        end
      end
    end
    text = <<~DSL
      item :ore do
        display "Ore"
      end
      recipe :smelt do
        uses :ore, 2
      end
    DSL
    doc = Crucible::Source.new(domain, text, grammar: grammar)
    changed = doc.edit_members([:recipe, :smelt], :inputs, members: [
      {insert: {target: :ore, attributes: {quantity: 3, chance: 0.5}}}
    ])
    expect(changed.source).to include("uses :ore, 3, chance: 0.5")
    expect(doc.workspace.records[[:recipe, :smelt]][:inputs]).to eq([{target: :ore, attributes: {quantity: 2}}])
  end
end
