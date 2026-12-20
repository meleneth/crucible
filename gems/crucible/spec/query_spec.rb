# frozen_string_literal: true
require "spec_helper"
require "crucible"

RSpec.describe Crucible::Query do
  let(:meta) do
    <<~META
      domain :factory do
        definition :material do
          property :display, :string
          property :tier, :integer
          property :category, :symbol
          property :optional_flag, :boolean, required: false
        end
        definition :recipe do
          property :display, :string
          relationship :inputs, target: :material, many: true, required: false, semantic: :consumes
          relationship :outputs, target: :material, many: true, required: false, semantic: :produces
        end
        projection :flow do
          processes :recipe
          focus :material
        end
      end
      workbench :factory do
        view :design, projection: :flow do
          query :high_tier, based_on: :all_materials do
            where :tier, :gte, 2
            where :optional_flag, :missing
            column :tier
            metric :incoming
            order_by :tier, direction: :desc
            group_by :category
          end
          query :all_materials, from: :material do
            column :display
          end
          query :missing_sources, based_on: :all_materials do
            audit :missing_producers
            metric :downstream
            where_metric :incoming, :eq, 0
          end
          query :blocked_recipes, from: :recipe do
            audit :blocked_processes
            metric :blocked_requirements
          end
          surface do
            layout :workspace do
              component :table, widget: :query_table, binding: :query, command: :select, query: :high_tier
              component :groups, widget: :query_groups, binding: :query, query: :high_tier
              component :total, widget: :query_count, binding: :query, query: :blocked_recipes
            end
          end
        end
      end
    META
  end

  let(:source) do
    <<~SOURCE
      material :ore do
        display "Ore"
        tier 2
        category :raw
      end
      material :bar do
        display "Bar"
        tier 3
        category :refined
      end
      material :coal do
        display "Coal"
        tier 2
        category :raw
      end
      material :flagged do
        display "Flagged"
        tier 4
        category :raw
        optional_flag false
      end
      recipe :smelt do
        display "Smelt"
        inputs [:ore, :coal]
        outputs [:bar]
      end
    SOURCE
  end

  def snapshot(seeds = [])
    contract = Crucible::MetaSource.new(meta)
    doc = Crucible::Source.new(contract.domain, source, grammar: contract.grammar)
    contract.workbench.snapshot(doc, seeds: {design: seeds}, catalog: true)[:views][:design]
  end

  it "resolves forward query references, filters typed fields, orders ties and groups deterministically" do
    queries = snapshot.fetch(:queries)
    result = queries.fetch(:high_tier)
    expect(result[:definition]).to eq(:material)
    expect(result[:columns].map { |column| column[:type] }).to eq(%i[integer integer])
    expect(result[:rows]).to eq([
      {id: [:material, :bar], values: [3, 1]},
      {id: [:material, :coal], values: [2, 0]},
      {id: [:material, :ore], values: [2, 0]}
    ])
    expect(result[:count]).to eq(3)
    expect(result[:groups]).to eq([{value: :raw, count: 2}, {value: :refined, count: 1}])
    expect(result).to be_frozen
    expect(snapshot[:queries]).to eq(queries)
  end

  it "uses the same seed-sensitive audit and dependency metrics as the workbench" do
    queries = snapshot.fetch(:queries)
    expect(queries[:missing_sources][:rows].map { |row| row[:id] }).to eq([[:material, :coal], [:material, :ore]])
    expect(queries[:blocked_recipes][:rows]).to eq([{id: [:recipe, :smelt], values: [1]}])
    # Both inputs belong to one all-of group; both seeded makes the recipe reachable.
    reached = snapshot([[:material, :ore], [:material, :coal]]).fetch(:queries)
    expect(reached[:missing_sources][:count]).to eq(0)
    expect(reached[:blocked_recipes][:count]).to eq(0)
    expect(reached[:high_tier][:rows]).to eq(queries[:high_tier][:rows])
  end

  it "rejects bad field and operand types, unknown metrics and audits, cycles, and invalid bindings" do
    [
      meta.sub("where :tier, :gte, 2", 'where :tier, :gte, "2"'),
      meta.sub("where :tier", "where :unknown"),
      meta.sub("metric :incoming", "metric :unknown"),
      meta.sub("audit :missing_producers", "audit :invented"),
      meta.sub("query :all_materials, from: :material", "query :all_materials, based_on: :high_tier"),
      meta.sub("based_on: :all_materials", "based_on: :unknown"),
      meta.sub("query: :blocked_recipes", "query: :unknown"),
      meta.sub("widget: :query_groups, binding: :query, query: :high_tier", "widget: :query_groups, binding: :query, query: :all_materials")
    ].each { |candidate| expect { Crucible::MetaSource.new(candidate) }.to raise_error(Crucible::Invalid) }
  end

  it "scopes query field choices through chained queries, even in forward-reference drafts" do
    editor = Crucible::MetaDocument.new(meta).snapshot
    workbench = editor[:tree].find { |node| node[:token] == :workbench }
    view = workbench[:children].first
    high = view[:children].find { |node| node[:token] == :query && node[:arguments] == [":high_tier"] }
    fields = editor[:choices][:scoped][high[:path].join(".")][:query_fields]
    expect(fields).to contain_exactly(":display", ":tier", ":category", ":optional_flag")
    expect(editor[:choices][:scoped][view[:path].join(".")][:view_queries]).to include(":high_tier", ":all_materials")
  end
end
