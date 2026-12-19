# frozen_string_literal: true
require "spec_helper"
require "crucible"
require "crucible/source"

RSpec.describe "composable language contracts" do
  let(:domain) { Crucible::Labs.rovlem_progression }
  let(:grammar) { Crucible::Labs.rovlem_progression_grammar(domain) }
  let(:text) { Crucible::Labs.rovlem_compact_source }
  let(:document) { Crucible::Source.new(domain, text, grammar: grammar) }
  let(:smelt) { [:action, :smelt] }

  it "compiles named concepts and projections into existing semantic contracts" do
    rel = domain.definition(:action)[:relationships][:inputs]
    expect(rel).to include(concept: :ingredient, semantic: :consumes, many: true,
                           target: :item, required: false)
    expect(domain.dependency_view(:production)).to include(processes: [:action], focus: [:item],
                                                           adjacent_by: [:category, :tier])
    expect(domain.schema[:relationship_semantics][:ingredient][:attributes]).to eq(
      {quantity: {type: :positive_count}})
    registry = Crucible::Affordances.new
      .register(:ingredient_editor, semantic: :ingredient, provides: [:edit])
      .register(:input_inspector, semantic: :consumes, provides: [:inspect])
    expect(registry.resolve(domain, rel)).to eq([:ingredient_editor, :input_inspector])
  end

  it "compiles compact repeated calls and aliases into canonical records" do
    fields = document.workspace.records.fetch(smelt)
    expect(fields[:display]).to eq("Smelt iron")
    expect(fields[:inputs]).to eq([{target: :ore, attributes: {quantity: 2}},
                                  {target: :coal, attributes: {quantity: 1}}])
    expect(fields[:alternatives]).to eq([:furnace, :forge])
    graph = document.workspace.dependency_graph(:production)
    expect(graph.unconnected_peers([:item, :iron])).to eq([[:item, :tin]])
    expect(graph.upstream([:item, :iron])).to include([:item, :ore], [:milestone, :forge])
  end

  it "projects compact and canonical spelling identically" do
    canonical = text.sub('consumes :ore, 2 # ore required per smelt', 'inputs [{target: :ore, attributes: {quantity: 2}}, {target: :coal, attributes: {quantity: 1}}]')
      .sub("  consumes :coal, 1\n", "")
    other = Crucible::Source.new(domain, canonical, grammar: grammar)
    expect(other.workspace.records).to eq(document.workspace.records)
    expect(other.workspace.dependency_graph(:production).graph_data).to eq(
      document.workspace.dependency_graph(:production).graph_data)
  end

  it "edits compact arguments through semantic provenance without rewriting trivia" do
    edge = document.workspace.dependency_graph(:production).incoming(smelt)
      .find { |entry| entry[:source] == [:item, :ore] }
    address = edge[:address] + [:attributes, :quantity]
    updated = document.edit({address => 5}, expected_revision: document.revision)
    expect(updated.source).to eq(text.sub("consumes :ore, 2", "consumes :ore, 5"))
    expect(updated.grammar).to equal(grammar)
    expect(updated.workspace.records[smelt][:inputs].first[:attributes][:quantity]).to eq(5)
    expect { updated.edit({address => 6}, expected_revision: document.revision) }.to raise_error(Crucible::Invalid)
    expect { document.edit({address => 0}) }.to raise_error(Crucible::Invalid)
  end

  it "renames compact references and aliases without changing unrelated text" do
    updated = document.rename([:item, :ore], :rich_ore)
    expect(updated.source).to eq(text.sub("item :ore do", "item :rich_ore do")
      .sub("consumes :ore, 2", "consumes :rich_ore, 2"))
    expect(updated.workspace.records[smelt][:inputs].first[:target]).to eq(:rich_ore)
    expect(document.edit({[smelt, :display] => "Smelt"}).source).to eq(
      text.sub('label "Smelt iron"', 'label "Smelt"'))
  end

  it "refuses ambiguous whole-entry edits and malformed or mixed source" do
    expect { document.edit({[smelt, :inputs] => []}) }.to raise_error(Crucible::Invalid)
    expect { Crucible::Source.new(domain, text.sub("consumes :ore, 2", "consumes :ore"), grammar: grammar) }
      .to raise_error(Crucible::Invalid)
    expect { Crucible::Source.new(domain, text.sub("consumes :coal, 1", "inputs []"), grammar: grammar) }
      .to raise_error(Crucible::Invalid)
    expect { Crucible::Source.new(domain, text.sub("consumes :ore, 2", "consumes :ore, system('false')"), grammar: grammar) }
      .to raise_error(Crucible::Invalid)
    expect { Crucible::Source.new(domain, text) }.to raise_error(Crucible::Invalid)
    expect { Crucible::Source.new(Crucible::Labs.rovlem_progression, text, grammar: grammar) }
      .to raise_error(Crucible::Invalid)
  end

  it "validates grammar declarations against the semantic contract" do
    expect do
      Crucible.grammar(domain) do
        declaration :action do
          entry(:consume, into: :inputs) { target }
        end
      end
    end.to raise_error(Crucible::Invalid)
    expect do
      Crucible.grammar(domain) do
        declaration :action do
          entry(:inputs, into: :inputs) { target; attribute :quantity }
        end
      end
    end.to raise_error(Crucible::Invalid)
  end

  it "reuses vocabulary in separate domains without sharing project syntax" do
    vocabulary = Crucible::Labs.rovlem_progression_vocabulary
    other = Crucible.domain(:other, vocabulary: vocabulary) do
      semantic_type :positive_count, base: :integer, minimum: 1
      definition(:item) { property :name, :string }
      definition(:build) { consumes :materials, :ingredient }
    end
    expect(other.definition(:build)[:relationships][:materials][:concept]).to eq(:ingredient)
    expect(other.schema[:relationship_semantics]).to eq(vocabulary.semantics)
    expect do
      Crucible.domain(:bad, vocabulary: vocabulary) do
        definition(:recipe) { produces :materials, :ingredient }
      end
    end.to raise_error(Crucible::Invalid)
  end
end
