# frozen_string_literal: true
require "spec_helper"
require "crucible"

RSpec.describe Crucible::Scenario do
  let(:meta) { Crucible::Labs.rovlem_meta_source }
  let(:source) { Crucible::Labs.rovlem_compact_source }

  def project(candidate = meta, text = source)
    contract = Crucible::MetaSource.new(candidate)
    document = Crucible::Source.new(contract.domain, text, grammar: contract.grammar)
    [document, contract.workbench.snapshot(document, catalog: true)[:views][:materials][:queries]]
  end

  it "compares named alternatives without modifying the workspace or baseline result" do
    document, queries = project
    balance = queries.fetch(:production_balance)
    expect(balance[:rows]).to eq([{id: [:action, :smelt], values: [2.0, 10.0, 20.0]}])
    expect(balance[:scenarios]).to eq([
      {id: :baseline, parameters: {speed: 1.0, ingredient_cost: 1.0}, count: 1, totals: [2.0, 10.0, 20.0]},
      {id: :faster_production, parameters: {speed: 1.5, ingredient_cost: 1.0}, count: 1, totals: [2.0, 15.0, 30.0]},
      {id: :scarce_ingredients, parameters: {speed: 1.0, ingredient_cost: 1.5}, count: 1, totals: [-1.5, 10.0, -15.0]},
      {id: :combined, parameters: {speed: 1.5, ingredient_cost: 1.5}, count: 1, totals: [-1.5, 15.0, -22.5]}
    ])
    expect(queries[:recipe_economics][:rows].first[:values]).to eq([6.0, 7.0, 9.0, 2.0, 10.0])
    expect(document.source).to eq(source)
    expect(balance).to be_frozen
    expect(project.last).to eq(queries)
  end

  it "re-runs inherited predicates for each alternative rather than reusing baseline identities" do
    candidate = meta.sub("query :recipe_economics, from: :action do", <<~META.chomp)
      query :only_profitable, based_on: :production_balance do
        where :adjusted_net, :gt, 0
        aggregate :mean_rate, :mean, :adjusted_rate
        compare_scenarios
      end
      query :recipe_economics, from: :action do
    META
    candidate = candidate.sub("column :adjusted_net", "where :adjusted_net, :gt, 0\ncolumn :adjusted_net")
    result = project(candidate).last.fetch(:only_profitable)
    expect(result[:scenarios].map { |row| row[:count] }).to eq([1, 1, 0, 0])
    expect(result[:scenarios].map { |row| row[:totals] }).to eq([[10.0], [15.0], [nil], [nil]])
  end

  it "supports parameter expressions in relationship scope and strict unknown values" do
    candidate = meta.sub("[:field, :unit_value]", "[:multiply, [:field, :unit_value], [:param, :ingredient_cost]]")
    expect(project(candidate).last[:recipe_economics][:rows].first[:values][1]).to eq(7.0)
    unknown = project(meta, source.sub("unit_value 2.0", "")).last[:production_balance]
    expect(unknown[:scenarios].map { |row| row[:totals][0] }).to eq([nil, nil, nil, nil])
  end

  it "rejects invalid defaults, alternatives, unknown parameters and non-comparison bindings" do
    [
      meta.sub("default: 1.0, minimum: 0.001", "default: 0, minimum: 0.001"),
      meta.sub("{speed: 1.5}", "{speed: -1}"),
      meta.sub("{speed: 1.5}", "{speed: false}"),
      meta.sub("{speed: 1.5}", "{made_up: 1.5}"),
      meta.sub("scenario :faster_production", "scenario :baseline"),
      meta.sub("scenario :faster_production", "scenario :scarce_ingredients"),
      meta.sub("[:param, :ingredient_cost]", "[:param, :unknown]"),
      meta.sub("compare_scenarios", ""),
      meta.gsub(/^\s*scenario :[^\n]+\n/, "")
    ].each { |candidate| expect { Crucible::MetaSource.new(candidate) }.to raise_error(Crucible::Invalid) }
  end

  it "describes the scenario contract in its own language dataset" do
    editor = Crucible::MetaDocument.new(meta).snapshot
    language = editor.fetch(:language)
    view = language[:contexts][:view][:declarations]
    expect(view[:parameter][:keywords].map { |slot| slot[:token] }).to eq(%i[default minimum maximum])
    expect(view[:scenario][:keywords].first[:format]).to eq(:hash)
    expect(language[:contexts][:query][:declarations]).to have_key(:compare_scenarios)
    expect(editor[:choices][:global][:expression_operators]).to include(":param")
  end
end
