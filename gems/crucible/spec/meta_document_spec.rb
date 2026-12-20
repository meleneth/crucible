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

  it "patches an authored declaration header without touching neighboring bytes" do
    domain = document.snapshot[:tree].find { |node| node[:token] == :domain }
    definition = domain[:children].find { |node| node[:arguments] == [":item"] }
    property = definition[:children].find { |node| node[:arguments] == [":tier", ":positive_count"] }
    updated = document.edit({"kind" => "replace", "path" => property[:path],
      "arguments" => [":tier", ":positive_count"], "keywords" => {"maximum" => "10"}}, expected_revision: document.revision)
    expect(updated.source).to eq(source.sub("property :tier, :positive_count", "property :tier, :positive_count, maximum: 10"))
    expect(Crucible::MetaSource.new(updated.source).domain.definition(:item)[:properties][:tier][:maximum]).to eq(10)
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
