# frozen_string_literal: true
require "spec_helper"
require "crucible"
require "crucible/source"

RSpec.describe Crucible::DependencyGraph do
  let(:domain) { Crucible::Labs.rovlem_progression }
  let(:document) { Crucible::Source.new(domain, Crucible::Labs.rovlem_progression_source) }
  let(:graph) { document.workspace.dependency_graph(:production) }
  let(:iron) { [:item, :iron] }
  let(:smelt) { [:action, :smelt] }
  let(:seeds) { [[:milestone, :smithing_20], [:milestone, :forge]] }

  it "projects typed direction, quantities and revision-local source addresses" do
    edge = graph.incoming(smelt).find { |e| e[:source] == [:item, :ore] }
    expect(edge).to include(role: :consumes, target: smelt, attributes: {quantity: 2},
                            address: [smelt, :inputs, 0])
    expect(graph.outgoing(smelt)).to include(a_hash_including(target: iron, role: :produces))
    expect(graph.upstream(iron)).to include([:action, :mine], [:milestone, :smithing_20])
    expect(graph.downstream(iron)).to include([:action, :craft_axe], [:item, :axe])
  end

  it "retains provenance and reprojects after an atomic source edit" do
    edge = graph.incoming(smelt).find { |e| e[:source] == [:item, :ore] }
    updated = document.edit({edge[:address] + [:attributes, :quantity] => 4},
                            expected_revision: document.revision)
    revised = updated.workspace.dependency_graph(:production)
    expect(revised.incoming(smelt).find { |e| e[:source] == [:item, :ore] }[:attributes][:quantity]).to eq(4)
    expect(graph.incoming(smelt).find { |e| e[:source] == [:item, :ore] }[:attributes][:quantity]).to eq(2)
    expect { updated.edit({}, expected_revision: document.revision) }.to raise_error(Crucible::Invalid)
  end

  it "separates isolated peers from dependency edges and other audit categories" do
    expect(graph.peers(iron)).to eq([[:item, :tin]])
    expect(graph.unconnected_peers(iron)).to eq([[:item, :tin]])
    expect(graph.upstream(iron)).not_to include([:item, :tin])
    expect(graph.coverage.find { |row| row[:id] == iron }[:unconnected_peers]).to eq([[:item, :tin]])
    audit = graph.audit(seeds: seeds)
    expect(audit[:unconnected]).to eq([[:item, :tin]])
    expect(audit[:missing_producers]).to include([:item, :oil])
    expect(audit[:missing_producers]).not_to include([:milestone, :smithing_20])
    expect(audit[:unused_products]).to include([:item, :axe], [:item, :slag])
  end

  it "requires all groups and at least one member of alternative groups" do
    expect(graph.reachability[:reachable]).to include([:item, :ore], [:item, :coal])
    expect(graph.reachability(seeds: [seeds.first])[:reachable]).not_to include(iron)
    expect(graph.reachability(seeds: [seeds.last])[:reachable]).not_to include(iron)
    expect(graph.reachability(seeds: seeds)[:reachable]).to include(iron, [:item, :axe])
    expect(graph.reachability(seeds: [seeds.first, [:milestone, :furnace]])[:reachable]).to include(iron)
    expect(graph.reachability[:blocked_processes][smelt]).to include(a_hash_including(field: :alternatives, match: :any))
    expect { graph.reachability(seeds: [smelt]) }.to raise_error(Crucible::Invalid)
  end

  it "distinguishes a structural cycle from an inaccessible cycle" do
    cycle = [[:action, :build_machine], [:action, :make_gear], [:item, :gear], [:item, :machine]]
    expect(graph.cycles).to eq([cycle])
    expect(graph.audit(seeds: seeds)[:blocked_cycles]).to eq([cycle])
    seeded = graph.audit(seeds: seeds + [[:item, :machine], [:item, :oil]])
    expect(seeded[:structural_cycles]).to eq([cycle])
    expect(seeded[:blocked_cycles]).to be_empty
    expect(seeded[:reachable]).to include(*cycle)
  end

  it "permits alternative producers and rejects an explicitly empty any group" do
    updated = document.edit({[smelt, :alternatives] => []}, insert: {
      [:action, :salvage] => {display: "Salvage iron", outputs: [{target: :iron, attributes: {quantity: 1}}]}
    })
    revised = updated.workspace.dependency_graph(:production)
    result = revised.reachability(seeds: seeds)
    expect(result[:reachable]).to include([:milestone, :forge])
    expect(result[:blocked_processes]).to have_key(smelt)
    expect { revised.reachability(seeds: [[:milestone, :missing]]) }.to raise_error(Crucible::Invalid)
    expect(revised.reachability[:reachable]).to include(iron, [:item, :axe])
  end

  it "explains AND and OR groups from the same reachability fixed point" do
    rows = graph.audit(seeds: seeds)[:progression]
    row = rows.find { |entry| entry[:id] == smelt }
    expect(row[:state]).to eq(:reachable)
    expect(row[:requirements]).to include(
      a_hash_including(field: :inputs, match: :all, satisfied: true, missing: []),
      a_hash_including(field: :alternatives, match: :any, satisfied: true,
        available: [[:milestone, :forge]], missing: [[:milestone, :furnace]]))
    blocked = graph.audit(seeds: [seeds.first])[:progression].find { |entry| entry[:id] == smelt }
    expect(blocked[:state]).to eq(:blocked)
    expect(blocked[:requirements]).to include(
      a_hash_including(field: :alternatives, satisfied: false, available: [], missing: [[:milestone, :furnace], [:milestone, :forge]]))
    empty = document.edit({[smelt, :alternatives] => []}).workspace.dependency_graph(:production)
    row = empty.audit(seeds: seeds)[:progression].find { |entry| entry[:id] == smelt }
    expect(row[:requirements]).to include(a_hash_including(field: :alternatives, targets: [], satisfied: false))
    expect { row[:requirements].clear }.to raise_error(FrozenError)
  end

  it "distinguishes acquisition alternatives, external gates, isolated peers and seeds" do
    updated = document.edit(insert: {
      [:action, :salvage] => {display: "Salvage iron", outputs: [{target: :iron, attributes: {quantity: 1}}]}
    })
    rows = updated.workspace.dependency_graph(:production).audit(seeds: [seeds.first])[:progression]
    lookup = rows.to_h { |row| [row[:id], row] }
    expect(lookup[iron]).to include(state: :reachable, producers: [
      {id: [:action, :salvage], reachable: true}, {id: smelt, reachable: false}])
    expect(lookup[[:item, :oil]][:state]).to eq(:external_gate)
    expect(lookup[[:item, :tin]][:state]).to eq(:unconnected)
    expect(lookup[seeds.first][:state]).to eq(:seeded)
    expect(lookup[[:item, :gear]][:state]).to eq(:blocked)
    expect(lookup[[:action, :mine]]).to include(state: :reachable, requirements: [])
  end

  it "exports revision-bound reports with JSON-compatible identity rows" do
    report = document.dependency_report(:production, seeds: seeds)
    expect(report[:revision]).to eq(document.revision)
    expect(report[:graph]).to eq(graph.graph_data)
    decoded = JSON.parse(JSON.generate(report))
    expect(decoded["audit"]["blocked_processes"]).to include(
      a_hash_including("id" => ["action", "build_machine"]))
    expect(decoded["audit"]["downstream_counts"]).to include(
      a_hash_including("id" => ["item", "iron"]))
  end

  it "is immutable and deterministic across record insertion order" do
    reordered = Crucible::Workspace.new(domain, document.workspace.records.to_a.reverse.to_h)
    expect(reordered.dependency_graph(:production).graph_data).to eq(graph.graph_data)
    expect { graph.edges.first[:attributes].clear }.to raise_error(FrozenError)
    expect(JSON.parse(domain.to_json)["dependency_views"]["production"]["focus"]).to eq(["item"])
  end

  it "rejects unknown roles, invalid match policies and unknown adjacency fields" do
    expect do
      Crucible.domain(:bad) { definition(:item) { relationship :bad, target: :item, semantic: :unknown } }
    end.to raise_error(Crucible::Invalid)
    expect do
      Crucible.domain(:bad) { definition(:item) { relationship :bad, target: :item, semantic: :produces, many: true, match: :any } }
    end.to raise_error(Crucible::Invalid)
    expect do
      Crucible.domain(:bad) do
        definition(:item) { property :name, :string }
        definition(:action) { relationship :product, target: :item, semantic: :produces }
        dependency_view :bad, processes: :action, focus: :item, adjacent_by: :unknown
      end
    end.to raise_error(Crucible::Invalid)
  end
end
