# frozen_string_literal: true
require "spec_helper"
require "crucible"

RSpec.describe Crucible::MetaDocument do
  let(:source) { Crucible::Labs.rovlem_meta_source }
  let(:document) { described_class.new(source) }

  it "bootstraps the language from an ordinary authored Crucible domain and dataset" do
    model = Crucible::MetaLanguage.document
    expect(model.domain.schema[:name]).to eq(:meta_language)
    catalog = Crucible::MetaLanguage.catalog
    property = catalog[:contexts][:definition][:declarations][:property]
    expect(property[:positional].map { |slot| slot[:token] }).to eq(%i[name type])
    expect(property[:keywords]).to include(a_hash_including(token: :catalog, format: :symbol))
    expect(model.workspace.records.keys).to include([:declaration, :domain_definition])
    expect(document.snapshot[:language]).to eq(catalog)
  end

  it "projects authored provider records and scope-sensitive choices from syntax" do
    catalog = Crucible::MetaLanguage.catalog
    expect(catalog[:contexts][:definition][:declarations][:property][:positional].last[:provider]).to eq(:types)
    expect(catalog[:choice_providers][:fields][:binding_scope]).to eq(context: :grammar, token: :declaration)
    snapshot = document.snapshot
    expect(snapshot[:choices][:global][:types]).to include(":string", ":positive_count")
    expect(snapshot[:choices][:global][:definitions]).to include(":item", ":action")
    grammar = snapshot[:tree].find { |node| node[:token] == :grammar }
    item, action = grammar[:children]
    scoped = snapshot[:choices][:scoped]
    expect(scoped[item[:path].join(".")][:fields]).to contain_exactly(":category", ":display", ":tier", ":unit_value", ":acquisition_seconds", ":material")
    expect(scoped[action[:path].join(".")][:relationships]).to include(":inputs", ":outputs", ":requirements")
    expect(scoped[action[:path].join(".")][:relationships]).not_to include(":display", ":tier")
    incomplete = described_class.new("domain :draft do\n  definition :uncompiled do\n  end\nend\n")
    expect(incomplete.snapshot[:choices][:global][:definitions]).to eq([":uncompiled"])
  end

  it "projects nested literal shapes without losing the original source" do
    source = "domain :draft do\n  definition :x do\n    relationship :members, target: [:x, :y], attributes: {count: {type: :integer, minimum: 1}}\n  end\nend\n"
    node = described_class.new(source).snapshot[:tree].first[:children].first[:children].first
    expect(node[:keywords][:target]).to eq("[:x, :y]")
    expect(node[:keyword_shapes][:target]).to eq(kind: :list, items: [
      {kind: :literal, value: ":x"}, {kind: :literal, value: ":y"}])
    expect(node[:keyword_shapes][:attributes]).to eq(kind: :map, entries: [
      {key: ":count", value: {kind: :map, entries: [
        {key: ":type", value: {kind: :literal, value: ":integer"}},
        {key: ":minimum", value: {kind: :literal, value: "1"}}
      ]}}
    ])
  end

  it "patches an authored declaration header without touching neighboring bytes" do
    domain = document.snapshot[:tree].find { |node| node[:token] == :domain }
    definition = domain[:children].find { |node| node[:arguments] == [":item"] }
    property = definition[:children].find { |node| node[:arguments] == [":unit_value", ":decimal"] }
    updated = document.edit({"kind" => "replace", "path" => property[:path],
      "arguments" => [":unit_value", ":decimal"], "keywords" => {"maximum" => "10"}}, expected_revision: document.revision)
    expect(updated.source).to eq(source.sub("property :unit_value, :decimal, minimum: 0, required: false", "property :unit_value, :decimal, maximum: 10"))
    expect(Crucible::MetaSource.new(updated.source).domain.definition(:item)[:properties][:unit_value][:maximum]).to eq(10)
    expect(document.source).to eq(source)
  end

  it "inserts and removes declarations against revision-local paths" do
    domain = document.snapshot[:tree].find { |node| node[:token] == :domain }
    added = document.edit({"kind" => "insert", "path" => domain[:path], "token" => "definition",
      "arguments" => [":extra"]}, expected_revision: document.revision)
    node = added.snapshot[:tree].find { |item| item[:token] == :domain }[:children].last
    expect(node[:arguments]).to eq([":extra"])
    property = added.edit({"kind" => "insert", "path" => node[:path], "token" => "property",
      "arguments" => [":name", ":string"]}, expected_revision: added.revision)
    expect(Crucible::MetaSource.new(property.source).domain.definition(:extra)[:properties]).to have_key(:name)
    removed = property.edit({"kind" => "remove", "path" => node[:path]}, expected_revision: property.revision)
    expect(removed.source).to eq(source)
    expect { added.edit({"kind" => "remove", "path" => node[:path]}, expected_revision: document.revision) }.to raise_error(Crucible::Invalid, /Stale/)
  end

  it "allows incomplete semantic drafts but rejects arbitrary expressions and illegal child calls" do
    partial = described_class.new("domain :partial do\nend\n")
    expect(partial.snapshot[:tree].first[:token]).to eq(:domain)
    expect { Crucible::MetaSource.new(partial.source) }.to raise_error(Crucible::Invalid)
    expect { described_class.new("domain :partial do\n  system('no')\nend\n") }.to raise_error(Crucible::Invalid)
    expect do
      partial.edit({"kind" => "insert", "path" => [0], "token" => "definition", "arguments" => ["system('no')"]},
        expected_revision: partial.revision)
    end.to raise_error(Crucible::Invalid)
    expect do
      partial.edit({"kind" => "insert", "path" => [0], "token" => "audit_panel"},
        expected_revision: partial.revision)
    end.to raise_error(Crucible::Invalid)
  end
end
