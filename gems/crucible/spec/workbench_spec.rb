# frozen_string_literal: true
require "spec_helper"
require "crucible"
require "crucible/source"

RSpec.describe Crucible::Workbench do
  let(:domain) { Crucible::Labs.rovlem_progression }
  let(:grammar) { Crucible::Labs.rovlem_progression_grammar(domain) }
  let(:source) { Crucible::Source.new(domain, Crucible::Labs.rovlem_compact_source, grammar: grammar) }
  let(:workbench) { Crucible::Labs.rovlem_progression_workbench(domain) }
  let(:iron) { [:item, :iron] }

  it "compiles immutable presentation declarations over existing projections" do
    view = workbench.schema[:views][:materials]
    expect(view).to include(projection: :production, shared_selection: true)
    expect(view[:panels].keys).to eq(%i[dependency_graph content_inspector coverage_matrix audit_panel])
    expect { view[:panels].clear }.to raise_error(FrozenError)
  end

  it "projects linked graph, inspector, coverage and audit panels with typed selection" do
    result = workbench.snapshot(source, selections: {materials: iron},
      seeds: {materials: [[:item, :ore], [:item, :coal], [:milestone, :smithing_20], [:milestone, :forge]]})
    expect(result[:revision]).to eq(source.revision)
    panels = result[:views][:materials][:panels]
    expect(panels.values.map { |panel| panel[:selected] }).to eq([iron] * 4)
    expect(panels.values.map { |panel| panel[:selection_key] }.uniq).to eq([:materials])
    expect(panels[:dependency_graph][:data][:nodes]).to include(a_hash_including(id: iron))
    expect(panels[:content_inspector][:data]).to include(
      unconnected_peers: [[:item, :tin]], reachable: true)
    expect(panels[:coverage_matrix][:data][:rows]).to include(a_hash_including(id: iron))
    expect(panels[:audit_panel][:data][:reachable]).to include(iron)
    expect(JSON.parse(JSON.generate(result))["views"]["materials"]["panels"]["content_inspector"]["selected"]).to eq(["item", "iron"])
  end

  it "optionally catalogs inspectors for local selection without further projection calls" do
    result = workbench.snapshot(source, catalog: true)
    catalog = result[:views][:materials][:inspectors]
    expect(catalog.find { |row| row[:id] == iron }[:data][:unconnected_peers]).to eq([[:item, :tin]])
    expect(catalog.map { |row| row[:id] }).to eq(source.workspace.records.keys.sort_by { |id| id.map(&:to_s) })
    expect(workbench.snapshot(source)[:views][:materials]).not_to have_key(:inspectors)
  end

  it "exposes the selected node explanation in both inspector and audit" do
    result = workbench.snapshot(source, selections: {materials: iron}, catalog: true)
    view = result[:views][:materials]
    expected = view[:analysis][:progression].find { |entry| entry[:id] == iron }
    expect(expected).to include(kind: :entity, state: :blocked)
    expect(view[:panels][:content_inspector][:data][:progression]).to eq(expected)
    expect(view[:inspectors].find { |entry| entry[:id] == iron }[:data][:progression]).to eq(expected)
  end

  it "ignores shared seeds that are processes in another projection" do
    mixed_domain = Crucible.domain(:mixed) do
      definition(:resource) { property :display, :string }
      definition :machine do
        property :display, :string
        relationship :fuel, target: :resource, semantic: :consumes
        relationship :output, target: :resource, semantic: :produces
      end
      definition(:assembly) { property :display, :string; relationship :output, target: :machine, semantic: :produces }
      dependency_view :construction, processes: :assembly, focus: :machine
      dependency_view :operation, processes: :machine, focus: :resource
    end
    doc = Crucible::Source.new(mixed_domain, <<~SOURCE)
      resource :ore do
        display "Ore"
      end
      resource :fuel do
        display "Fuel"
      end
      machine :drill do
        display "Drill"
        fuel :fuel
        output :ore
      end
    SOURCE
    bench = Crucible.workbench(:mixed, domain: mixed_domain) do
      view(:build, projection: :construction) { audit_panel }
      view(:operate, projection: :operation) { audit_panel }
    end
    seed = [:machine, :drill]
    views = bench.snapshot(doc, seeds: {build: [seed], operate: [seed]})[:views]
    expect(views[:build][:ignored_seeds]).to eq([])
    expect(views[:build][:panels][:audit_panel][:data][:reachable]).to include(seed)
    expect(views[:operate][:ignored_seeds]).to eq([seed])
    expect(views[:operate][:panels][:audit_panel][:data][:progression].find { |row| row[:id] == seed }).to include(kind: :process, state: :blocked)
    expect(views[:operate][:panels][:audit_panel][:data][:reachable]).not_to include(seed)
  end

  it "includes typed editing contracts in the inspector catalog" do
    result = workbench.snapshot(source, catalog: true)
    inspector = result[:views][:materials][:inspectors].find { |entry| entry[:id] == [:action, :smelt] }[:data]
    inputs = inspector[:member_editors].find { |entry| entry[:field] == :inputs }
    expect(inputs[:mode]).to eq(:compact)
    expect(inputs[:candidates]).to include(a_hash_including(id: [:item, :tin]))
  end

  it "exposes resolved affordances rather than hard-coded project widgets" do
    result = workbench.snapshot(source, selections: {materials: [:action, :smelt]})
    inspector = result[:views][:materials][:panels][:content_inspector][:data]
    expect(inspector[:record][:affordances][:inputs]).to include(
      {name: :quantity_editor, semantic: :ingredient, provides: [:inspect, :edit]},
      {name: :dependency_inspector, semantic: :consumes, provides: [:inspect, :navigate]})
  end

  it "reprojects a new AST revision without modifying the workbench contract" do
    updated = source.edit_members([:action, :smelt], :inputs, members: [
      0, 1, {insert: {target: :tin, attributes: {quantity: 1}}}
    ])
    original = workbench.snapshot(source, selections: {materials: iron})
    revised = workbench.snapshot(updated, selections: {materials: iron})
    expect(revised[:revision]).not_to eq(original[:revision])
    old_panel = original[:views][:materials][:panels][:content_inspector][:data]
    new_panel = revised[:views][:materials][:panels][:content_inspector][:data]
    expect(old_panel[:unconnected_peers]).to eq([[:item, :tin]])
    expect(new_panel[:unconnected_peers]).to be_empty
    expect(new_panel[:upstream]).to include([:item, :tin])
  end

  it "rejects unknown view state, selection, projection and duplicate panels" do
    expect { workbench.snapshot(source, selections: {unknown: iron}) }.to raise_error(Crucible::Invalid)
    expect { workbench.snapshot(source, selections: {materials: [:item, :missing]}) }.to raise_error(Crucible::Invalid)
    expect do
      Crucible.workbench(:bad, domain: domain) { view(:broken, projection: :unknown) { dependency_graph } }
    end.to raise_error(Crucible::Invalid)
    expect do
      Crucible.workbench(:bad, domain: domain) do
        view :materials, projection: :production do
          dependency_graph :panel
          content_inspector :panel
        end
      end
    end.to raise_error(Crucible::Invalid)
  end

  it "supports independent views and unselected inspectors" do
    other = Crucible.workbench(:other, domain: domain) do
      view(:graph, projection: :production) { dependency_graph }
      view(:detail, projection: :production) { content_inspector }
    end
    result = other.snapshot(source, selections: {detail: iron})
    expect(result[:views][:graph][:panels][:dependency_graph]).not_to have_key(:selection_key)
    expect(result[:views][:detail][:panels][:content_inspector][:selected]).to eq(iron)
    expect(other.snapshot(source)[:views][:detail][:panels][:content_inspector][:data]).to eq({record: nil})
  end
end
