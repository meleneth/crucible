# frozen_string_literal: true
require "spec_helper"
require "crucible"

RSpec.describe Crucible::Sensitivity do
  let(:meta) { Crucible::Labs.rovlem_meta_source }
  let(:source) { Crucible::Labs.rovlem_compact_source }

  def project(candidate = meta, text = source)
    contract = Crucible::MetaSource.new(candidate)
    document = Crucible::Source.new(contract.domain, text, grammar: contract.grammar)
    contract.workbench.snapshot(document, catalog: true)[:views][:materials][:queries]
  end

  it "sweeps each parameter independently and reports exact reference deltas and adjacent slopes" do
    result = project.fetch(:production_balance)
    speed, scarcity = result[:sweeps]
    expect(speed.values_at(:id, :parameter, :based_on)).to eq([:speed_curve, :speed, :baseline])
    expect(speed[:anchor_parameters]).to eq(speed: 1.0, ingredient_cost: 1.0)
    expect(speed[:metrics].map { |metric| metric[:name] }).to eq(%i[count mean_net mean_rate mean_net_rate])
    expect(speed[:anchor_outputs]).to eq([1, 2.0, 10.0, 20.0])
    expect(speed[:points].map { |point| point[:outputs] }).to eq([
      [1, 2.0, 5.0, 10.0], [1, 2.0, 10.0, 20.0], [1, 2.0, 15.0, 30.0], [1, 2.0, 20.0, 40.0]
    ])
    expect(speed[:points].first[:slope]).to eq([nil, nil, nil, nil])
    expect(speed[:points].last[:delta]).to eq([0, 0.0, 10.0, 20.0])
    expect(speed[:points].last[:slope]).to eq([0.0, 0.0, 10.0, 20.0])
    expect(scarcity[:based_on]).to eq(:faster_production)
    expect(scarcity[:anchor_parameters]).to eq(speed: 1.5, ingredient_cost: 1.0)
    expect(scarcity[:anchor_outputs]).to eq([1, 2.0, 15.0, 30.0])
    expect(scarcity[:points].map { |point| point[:outputs].last }).to eq([82.5, 30.0, 3.75, -22.5, -75.0])
    expect(scarcity[:points].drop(1).map { |point| point[:slope].last }).to eq([-105.0] * 4)
    expect(result[:scenarios].size).to eq(4)
    expect(result[:rows].first[:values]).to eq([2.0, 10.0, 20.0])
    expect(result).to be_frozen
    expect(project[:production_balance]).to eq(result)
  end

  it "shares identical scenario and sweep assignments in a single evaluation pass" do
    # 4 named assignments including baseline, 2 additional speed points,
    # 3 additional scarcity points; overlapping anchor/sample maps are reused.
    expect(Crucible::Query).to receive(:evaluate_once).exactly(9).times.and_call_original
    project
  end

  it "bounds samples across an entire view rather than just per sweep" do
    domain = Crucible::MetaSource.new(meta).domain
    builder = Crucible::Scenario::Builder.new(domain)
    builder.parameter(:speed, :integer, default: 1)
    builder.sweep(:a, parameter: :speed, values: (1..12).to_a)
    builder.sweep(:b, parameter: :speed, values: (1..12).to_a)
    expect { builder.sweep(:c, parameter: :speed, values: [1, 2]) }.to raise_error(Crucible::Invalid, /Too many sweep points/)
  end

  it "re-evaluates derived filters at every point and propagates missing numeric values" do
    candidate = meta.sub("query :recipe_economics, from: :action do", <<~META.chomp)
      query :profitable, based_on: :production_balance do
        where :adjusted_net, :gt, 0
        aggregate :net, :mean, :adjusted_net
        compare_sweep :scarcity_curve
      end
      query :recipe_economics, from: :action do
    META
    result = project(candidate)[:profitable][:sweeps].first
    expect(result[:points].map { |point| point[:outputs] }).to eq([
      [1, 5.5], [1, 2.0], [1, 0.25], [0, nil], [0, nil]
    ])
    expect(result[:points][3][:slope]).to eq([-4.0, nil])
    unknown = project(meta, source.sub("unit_value 2.0", ""))[:production_balance][:sweeps].first
    expect(unknown[:points].all? { |point| point[:outputs][1].nil? && point[:delta][1].nil? && point[:slope][1].nil? }).to be(true)
  end

  it "accepts a sweep whose anchor is not sampled, and avoids inheriting an ancestor's sweep setting" do
    candidate = meta.sub("values: [0.5, 1.0, 1.5, 2.0]", "values: [0.5, 1.5, 2.0]")
    result = project(candidate)
    speed = result[:production_balance][:sweeps].first
    expect(speed[:anchor_outputs]).to eq([1, 2.0, 10.0, 20.0])
    expect(speed[:points].map { |point| point[:value] }).to eq([0.5, 1.5, 2.0])
    expect(result[:recipe_economics]).not_to have_key(:sweeps)
  end

  it "rejects an invalid parameter domain, reference, ordering, duplicate, or query binding" do
    [
      meta.sub("parameter: :speed", "parameter: :unknown"),
      meta.sub("based_on: :faster_production", "based_on: :missing"),
      meta.sub("values: [0.5, 1.0, 1.5, 2.0]", "values: [1.0]"),
      meta.sub("values: [0.5, 1.0, 1.5, 2.0]", "values: [1.0, 1.0]"),
      meta.sub("values: [0.5, 1.0, 1.5, 2.0]", "values: [2.0, 1.0]"),
      meta.sub("values: [0.5, 1.0, 1.5, 2.0]", "values: [0, 1]"),
      meta.sub("values: [0.5, 1.0, 1.5, 2.0]", "values: [false, true]"),
      meta.sub("compare_sweep :speed_curve", "compare_sweep :missing"),
      meta.sub("compare_sweep :scarcity_curve", "compare_sweep :speed_curve"),
      meta.gsub(/^\s*compare_sweep :[^\n]+\n/, "")
    ].each { |candidate| expect { Crucible::MetaSource.new(candidate) }.to raise_error(Crucible::Invalid) }
    candidate = meta.sub("sweep :speed_curve,", "parameter :flag, :boolean, default: true\nsweep :speed_curve,")
      .sub("parameter: :speed, values: [0.5, 1.0, 1.5, 2.0]", "parameter: :flag, values: [false, true]")
    expect { Crucible::MetaSource.new(candidate) }.to raise_error(Crucible::Invalid, /numeric/)
  end

  it "projects scoped parameter, reference and sweep choices from the language dataset" do
    editor = Crucible::MetaDocument.new(meta).snapshot
    view = editor[:tree].find { |node| node[:token] == :workbench }[:children].first
    choices = editor[:choices][:scoped][view[:path].join(".")]
    expect(choices[:view_parameters]).to contain_exactly(":speed", ":ingredient_cost")
    expect(choices[:view_scenarios]).to include(":baseline", ":faster_production")
    expect(choices[:view_sweeps]).to contain_exactly(":speed_curve", ":scarcity_curve")
    expect(editor[:choices][:global][:project_widgets]).to include(":query_sweep")
  end
end
