# frozen_string_literal: true
require "spec_helper"
require "crucible/charts"

RSpec.describe Crucible::Charts::Graph do
  let(:nodes) do
    [{id: [:item, :iron], label: "Iron", focused: true},
     {id: [:action, :smelt], label: "Smelt"},
     {id: [:item, :tin], label: "Tin"}]
  end
  let(:edges) do
    [{source: [:action, :smelt], target: [:item, :iron], role: :produces,
      attributes: {quantity: 1}, address: [[:action, :smelt], :outputs, 0]}]
  end

  it "compiles typed identities and retains isolated peers, attributes and provenance" do
    spec = Crucible::Charts.graph(:production, nodes: nodes, edges: edges)
    expect(spec).to include("version" => 1, "type" => "graph", "directed" => true)
    expect(spec["nodes"].map { |n| n["id"] }).to include(["item", "tin"])
    expect(spec["edges"].first).to include("source" => ["action", "smelt"],
      "attributes" => {"quantity" => 1}, "address" => [["action", "smelt"], "outputs", 0])
    expect(JSON.parse(JSON.generate(spec))).to eq(spec)
    expect(spec).to eq(Crucible::Charts.graph(:production, nodes: nodes, edges: edges))
  end

  it "rejects dangling edges, duplicate normalized identities and non-data metadata" do
    expect { Crucible::Charts.graph(:bad, nodes: nodes, edges: [{source: :unknown, target: [:item, :iron]}]) }
      .to raise_error(Crucible::Charts::Invalid)
    expect { Crucible::Charts.graph(:bad, nodes: nodes + [{id: ["item", "iron"], label: "Duplicate"}], edges: []) }
      .to raise_error(Crucible::Charts::Invalid)
    expect { Crucible::Charts.graph(:bad, nodes: [{id: :a, label: "A", value: Float::NAN}], edges: []) }
      .to raise_error(Crucible::Charts::Invalid)
  end

  it "preserves valid directed cycles and parallel edges" do
    links = [{source: :a, target: :b}, {source: :b, target: :a}, {source: :a, target: :b}]
    spec = Crucible::Charts.graph(:cycle, nodes: [{id: :a, label: "A"}, {id: :b, label: "B"}], edges: links)
    expect(spec["edges"].size).to eq(3)
  end
end
