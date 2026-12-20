# frozen_string_literal: true
require "spec_helper"
require "crucible"

RSpec.describe Crucible::EditorComposition do
  let(:records) { Crucible::MetaLanguage.document.workspace.records }

  def changed(id, fields)
    key = [:editor_component, id]
    records.merge(key => records.fetch(key).merge(fields))
  end

  it "compiles the ordinary language-design records into a stable ordered surface" do
    surface = described_class.project(records).fetch(:meta_editor)
    expect(surface).to eq(Crucible::MetaLanguage.catalog[:surfaces][:meta_editor])
    expect(surface[:children].map { |item| item[:id] }).to eq(%i[meta_inspect meta_stale meta_body])
    detail = surface[:children].last[:children].last
    expect(detail[:children].map { |item| item[:command] }).to eq([nil, :replace, :remove, :insert])
    expect(surface).to be_frozen
  end

  it "changes order, visibility and labels without changing the primitive renderer" do
    surface = described_class.project(changed(:meta_inspect, position: 4, display: "Parse draft", visible: :stale)).fetch(:meta_editor)
    expect(surface[:children].map { |item| item[:id] }).to eq(%i[meta_stale meta_body meta_inspect])
    expect(surface[:children].last).to include(display: "Parse draft", visible: :stale, command: :inspect)
  end

  it "rejects duplicate positions, unknown commands and incompatible bindings" do
    expect { described_class.project(changed(:meta_inspect, position: 1)) }.to raise_error(Crucible::Invalid, /positions/)
    expect { described_class.project(changed(:meta_inspect, command: :eval)) }.to raise_error(Crucible::Invalid, /command/)
    expect { described_class.project(changed(:meta_replace, binding: :draft)) }.to raise_error(Crucible::Invalid, /binding/)
    expect { described_class.project(changed(:meta_remove, confirmation: "")) }.to raise_error(Crucible::Invalid, /confirmation/)
  end

  it "rejects disconnected cycles and children of leaf widgets" do
    expect { described_class.project(changed(:meta_body, parent: :meta_detail)) }.to raise_error(Crucible::Invalid, /cyclic/)
    expect { described_class.project(changed(:meta_remove, parent: :meta_tree)) }.to raise_error(Crucible::Invalid, /parent/)
  end
end
