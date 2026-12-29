# frozen_string_literal: true
require "spec_helper"
require "crucible"

RSpec.describe "Authored project design surfaces" do
  let(:source) do
    <<~META
      domain :factory do
        definition(:material) do
          property :display, :string
        end
        definition :process do
          property :display, :string
          relationship :inputs, target: :material, many: true, required: false, semantic: :consumes
        end
        projection :flow do
          processes :process
          focus :material
        end
      end
      workbench :factory do
        view :design, projection: :flow do
          synchronize_selection
          surface do
            layout :root, binding: :columns do
              component :materials, widget: :record_list, binding: :records, command: :select, definition: :material
              layout :details do
                component :properties, widget: :record_properties, binding: :record, command: :edit_properties
                component :graph, widget: :dependency_graph, binding: :graph, command: :select
              end
            end
          end
        end
      end
    META
  end

  it "compiles nested components and derives analytical panel requirements" do
    contract = Crucible::MetaSource.new(source)
    view = contract.workbench.schema[:views][:design]
    expect(view[:panels]).to eq(dependency_graph: {kind: :dependency_graph})
    expect(view[:surface]).to include(id: :root, widget: :layout, binding: :columns)
    expect(view[:surface][:children].first).to include(widget: :record_list, definition: :material, command: :select)
    doc = Crucible::Source.new(contract.domain, "material :ore do\n  display \"Ore\"\nend\n")
    snapshot = contract.workbench.snapshot(doc, catalog: true)[:views][:design]
    expect(snapshot[:surface]).to eq(view[:surface])
    expect(snapshot[:inspectors].map { |entry| entry[:id] }).to eq([[:material, :ore]])
    expect(snapshot[:panels][:dependency_graph][:data][:nodes]).to include(a_hash_including(id: [:material, :ore]))
  end

  it "compiles a tabbed surface and exposes its authored labels and visibility" do
    candidate = source.sub("binding: :columns", "binding: :tabs")
      .sub("layout :details do", 'layout :details, binding: :tabs, display: "Details" do')
    surface = Crucible::MetaSource.new(candidate).workbench.schema[:views][:design][:surface]
    expect(surface).to include(binding: :tabs)
    expect(surface[:children].last).to include(binding: :tabs, display: "Details")
    expect(Crucible::MetaDocument.new(candidate).snapshot[:choices][:global][:layout_bindings]).to include(":tabs")
  end

  it "compiles labeled navigation and exposes the binding in the Meta-DSL editor" do
    candidate = source.sub("binding: :columns", 'binding: :navigation, display: "Browse"')
    surface = Crucible::MetaSource.new(candidate).workbench.schema[:views][:design][:surface]
    expect(surface).to include(binding: :navigation, display: "Browse")
    expect(Crucible::MetaDocument.new(candidate).snapshot[:choices][:global][:layout_bindings]).to include(":navigation")
  end

  it "rejects incompatible commands, unknown definitions and duplicate identities" do
    [
      source.sub("command: :select", "command: :delete"),
      source.sub("definition: :material", "definition: :unknown"),
      source.sub("component :graph", "component :materials"),
      source.sub("binding: :columns", "binding: :arbitrary"),
      source.sub("binding: :columns", "binding: :columns, visible: :stale")
    ].each { |candidate| expect { Crucible::MetaSource.new(candidate) }.to raise_error(Crucible::Invalid) }
  end

  it "exposes the nested surface grammar and current domain definition choices to the AST editor" do
    snapshot = Crucible::MetaDocument.new(source).snapshot
    layout = snapshot[:language][:contexts][:layout][:declarations]
    expect(layout[:layout][:child]).to eq(:layout)
    expect(layout[:component][:keywords]).to include(a_hash_including(token: :definition, provider: :definitions))
    expect(snapshot[:choices][:global][:project_widgets]).to include(":record_list", ":dependency_graph")
    expect(snapshot[:choices][:global][:definitions]).to contain_exactly(":material", ":process")
  end
end
