# frozen_string_literal: true
require "spec_helper"
require "crucible"

RSpec.describe Crucible::QueryExpression do
  let(:meta) { Crucible::Labs.rovlem_meta_source }
  let(:source) { Crucible::Labs.rovlem_compact_source }

  def results(meta_text = meta, source_text = source)
    contract = Crucible::MetaSource.new(meta_text)
    doc = Crucible::Source.new(contract.domain, source_text, grammar: contract.grammar)
    contract.workbench.snapshot(doc, catalog: true)[:views][:materials][:queries]
  end

  it "projects typed relationship arithmetic, aggregate totals and per-group values" do
    queries = results
    economics = queries.fetch(:recipe_economics)
    expect(economics[:rows]).to eq([{id: [:action, :smelt], values: [6.0, 7.0, 9.0, 2.0, 10.0]}])
    expect(economics[:totals]).to eq([2.0, 1])
    expect(queries[:material_catalog][:totals]).to eq([5.25, 4])
    expect(queries[:material_catalog][:groups]).to include({value: :bar, count: 2, values: [8.0, 2]})
    expect(results).to eq(queries)
  end

  it "propagates unknown values and recomputes after source changes" do
    unknown = results(meta, source.sub("unit_value 2.0", ""))[:recipe_economics]
    expect(unknown[:rows].first[:values]).to eq([6.0, nil, 9.0, nil, 10.0])
    expect(unknown[:totals]).to eq([nil, 0])
    expect(results(meta, source.sub("duration_seconds 6.0", "duration_seconds 12.0"))[:recipe_economics][:rows].first[:values].last).to eq(5.0)
  end

  it "resolves forward and inherited calculations and accepts their typed predicate and group references" do
    candidate = meta.sub("query :recipe_economics, from: :action do", <<~META.chomp)
      query :profitable, based_on: :recipe_economics do
        where :net_value, :gt, 0
        column :net_value
        group_by :net_value
        aggregate :net, :sum, :net_value
      end
      query :recipe_economics, from: :action do
        calculate :forward, [:calc, :net_value]
        column :forward
    META
    result = results(candidate)
    expect(result[:recipe_economics][:rows].first[:values].first).to eq(2.0)
    expect(result[:profitable][:rows]).to eq([{id: [:action, :smelt], values: [2.0]}])
    expect(result[:profitable][:groups]).to eq([{value: 2.0, count: 1, values: [2.0]}])
    editor = Crucible::MetaDocument.new(candidate).snapshot
    view = editor[:tree].find { |node| node[:token] == :workbench }[:children].find { |node| node[:token] == :view && node[:arguments].first == ":materials" }
    query = view[:children].find { |node| node[:token] == :query && node[:arguments].first == ":profitable" }
    expect(editor[:choices][:scoped][query[:path].join(".")][:query_fields]).to include(":net_value", ":forward", ":duration_seconds")
  end

  it "preserves additive and multiplicative semantics and makes explicit fallbacks possible" do
    candidate = meta.sub("query :recipe_economics, from: :action do", <<~META.chomp)
      query :recipe_economics, from: :action do
        calculate :additive, [:sum, [:related, :inputs, [:field, :unit_value]]]
        calculate :multiplicative, [:product, [:related, :inputs, [:field, :unit_value]]]
        calculate :fallback, [:coalesce, [:divide, 1, 0], 7]
        column :additive
        column :multiplicative
        column :fallback
    META
    expect(results(candidate)[:recipe_economics][:rows].first[:values].first(3)).to eq([5.0, 6.0, 7])
  end

  it "rejects invalid expressions, unknown fields, unscoped edges and calculation cycles" do
    [
      meta.sub("[:field, :unit_value]", "[:field, :invented]"),
      meta.sub("[:sum, [:related, :inputs", "[:sum, [:related, :invented"),
      meta.sub("[:subtract, [:calc, :output_value], [:calc, :input_cost]]", "[:calc, :net_value]"),
      meta.sub("[:field, :duration_seconds]", "[:edge, :quantity]"),
      meta.sub("[:field, :duration_seconds]", '"not numeric"'),
      meta.sub("aggregate :average_net, :mean", "aggregate :average_net, :invented")
    ].each { |candidate| expect { Crucible::MetaSource.new(candidate) }.to raise_error(Crucible::Invalid) }
  end

  it "uses explicit reduction identities and strict missingness" do
    expect(described_class.reduce(:sum, [])).to eq(0)
    expect(described_class.reduce(:product, [])).to eq(1)
    expect(described_class.reduce(:product, [1.5, 2.0])).to eq(3.0)
    expect(described_class.reduce(:sum, [1.5, 2.0])).to eq(3.5)
    expect(described_class.reduce(:mean, [])).to be_nil
    expect(described_class.reduce(:sum, [1, nil])).to be_nil
    expect(described_class.reduce(:count_present, [false, nil, 0])).to eq(2)
    expect(described_class.reduce(:count, [false, nil, 0])).to eq(3)
    expect(described_class.reduce(:product, [described_class::MAX_MAGNITUDE, 2])).to be_nil
  end
end
