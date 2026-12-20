# frozen_string_literal: true
require "spec_helper"
require "crucible"

RSpec.describe Crucible::ProductionPlan do
  let(:meta) { Crucible::Labs.rovlem_meta_source }
  let(:source) { Crucible::Labs.rovlem_compact_source }

  def project(text = source, candidate = meta, seeds: [])
    contract = Crucible::MetaSource.new(candidate)
    document = Crucible::Source.new(contract.domain, text, grammar: contract.grammar)
    contract.workbench.snapshot(document, seeds: {materials: seeds}, catalog: true)[:views][:materials][:plans][:iron_batch]
  end

  let(:coal_recipe) do
    <<~DSL
      action :mine_coal do
        label "Mine coal"
        duration_seconds 4.0
        consumes :tin, 2
        produces :coal, 3
        produces :ore, 2
      end
    DSL
  end

  it "expands a target into whole batches, external demand and separately audited gates" do
    result = project
    expect(result[:status]).to eq(:expanded)
    expect(result[:external]).to eq([{id: [:item, :coal], quantity: 100, unit_value: 3.0, value: 300.0}, {id: [:item, :ore], quantity: 200, unit_value: 2.0, value: 400.0}])
    expect(result[:external_value]).to eq(700.0)
    expect(result[:steps].map { |step| [step[:process], step[:batches], step[:seconds]] }).to eq([[[:action, :smelt], 100, 600.0]])
    expect(result[:production_seconds]).to eq(600.0)
    expect(result[:total_batches]).to eq(100)
    expect(result[:gates].map { |gate| [gate[:field], gate[:match], gate[:reachable]] }).to eq([
      [:requirements, :all, false], [:alternatives, :any, false]
    ])
    reached = project(source, meta, seeds: [[:milestone, :smithing_20], [:milestone, :forge]])
    expect(reached[:gates].all? { |gate| gate[:reachable] }).to be(true)
    expect(reached[:external]).to eq(result[:external])
    expect(result).to be_frozen
    expect(project).to eq(result)
  end

  # Mine coal also produces ore. Buy the remaining ore after using the
  # byproduct instead of running additional batches to satisfy ore demand.
  let(:external_ore) { meta.sub("quantity: 100 do", "quantity: 100 do\nexternal [:item, :ore]") }

  it "can run a multi-output recipe again for its second output" do
    result = project(source + coal_recipe)
    expect(result[:steps].map { |step| step[:batches] }).to eq([34, 66, 100])
    expect(result[:external]).to eq([{id: [:item, :tin], quantity: 200, unit_value: 7.0, value: 1400.0}])
    expect(result[:surplus]).to eq([{id: [:item, :coal], quantity: 200}])
  end

  it "recursively expands shared demands, rounds batches and reuses byproducts" do
    result = project(source + coal_recipe, external_ore)
    expect(result[:external]).to eq([{id: [:item, :ore], quantity: 132, unit_value: 2.0, value: 264.0}, {id: [:item, :tin], quantity: 68, unit_value: 7.0, value: 476.0}])
    expect(result[:external_value]).to eq(740.0)
    expect(result[:surplus]).to eq([{id: [:item, :coal], quantity: 2}])
    expect(result[:steps].map { |step| [step[:process], step[:batches]] }).to eq([[[:action, :mine_coal], 34], [[:action, :smelt], 100]])
    expect(result[:total_batches]).to eq(134)
    expect(result[:production_seconds]).to eq(736.0)
  end

  it "requires explicit decisions for competing recipes and permits external supply overrides" do
    alternative = coal_recipe.sub(":mine_coal", ":alternate_coal")
    ambiguous = project(source + coal_recipe + alternative)
    expect(ambiguous[:status]).to eq(:unresolved)
    expect(ambiguous[:diagnostics]).to include(a_hash_including(kind: :ambiguous_recipe, id: [:item, :coal]))
    expect(ambiguous[:production_seconds]).to be_nil
    selected = external_ore.sub("quantity: 100 do", "quantity: 100 do\nrecipe [:item, :coal], using: [:action, :mine_coal]")
    expect(project(source + coal_recipe + alternative, selected)[:production_seconds]).to eq(736.0)
    external = external_ore.sub("quantity: 100 do", "quantity: 100 do\nexternal [:item, :coal]")
    expect(project(source + coal_recipe + alternative, external)[:production_seconds]).to eq(600.0)
  end

  it "detects production cycles, missing targets and unknown durations without inventing totals" do
    cyclic = coal_recipe.sub("consumes :tin, 2", "consumes :iron, 2")
    result = project(source + cyclic)
    expect(result[:status]).to eq(:unresolved)
    expect(result[:diagnostics]).to include(a_hash_including(kind: :cycle, path: [[:item, :iron], [:item, :coal], [:item, :iron]]))
    expect(result[:total_batches]).to be_nil
    expect(project("")[:diagnostics]).to eq([{kind: :missing_resource, id: [:item, :iron]}])
    unknown = project(source.sub("duration_seconds 6.0", ""))
    expect(unknown[:status]).to eq(:expanded)
    expect(unknown[:production_seconds]).to be_nil
    expect(project(source.sub("unit_value 2.0", ""))[:external_value]).to be_nil
  end

  it "rejects invalid plan contracts and projects its authored editor grammar" do
    [
      meta.sub("quantity: 100 do", "quantity: 0 do"),
      meta.sub("quantity: 100 do", "quantity: 1.5 do"),
      meta.sub("target: [:item, :iron]", "target: [:action, :smelt]"),
      meta.sub("plan: :iron_batch", "plan: :unknown"),
      meta.sub("quantity: 100 do", "quantity: 100 do\nrecipe [:item, :coal], using: [:item, :iron]")
    ].each { |candidate| expect { Crucible::MetaSource.new(candidate) }.to raise_error(Crucible::Invalid) }
    editor = Crucible::MetaDocument.new(meta).snapshot
    expect(editor[:language][:contexts][:plan][:declarations].keys).to contain_exactly(:recipe, :external)
    view = editor[:tree].find { |node| node[:token] == :workbench }[:children].first
    expect(editor[:choices][:scoped][view[:path].join(".")][:view_plans]).to include(":iron_batch")
  end
end
