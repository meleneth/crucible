# frozen_string_literal: true
require "spec_helper"
require "crucible"
require "crucible/source"

RSpec.describe "Independent classification catalogs" do
  let(:meta) { Crucible::Labs.rovlem_meta_source }
  let(:contract) { Crucible::MetaSource.new(meta) }
  let(:source) { Crucible::Labs.rovlem_compact_source }
  let(:document) { Crucible::Source.new(contract.domain, source, grammar: contract.grammar) }

  def views(doc = document)
    contract.workbench.snapshot(doc, catalog: true)[:views][:materials]
  end

  it "authors named catalogs with independently typed metadata and optional classifications" do
    expect(contract.domain.catalogs).to eq(%i[category tier material habitat])
    expect(contract.domain.definition(:material)[:properties][:rank][:type]).to eq(:positive_count)
    expect(document.workspace.records[[:item, :ore]]).to include(material: :iron, category: :ore, tier: :metalworking)
    expect(document.workspace.records[[:item, :iron]]).to include(material: :iron, category: :bar)
    expect(document.workspace.records[[:fish, :perch]]).to include(habitat: :lake)
    expect(document.workspace.records[[:item, :coal]]).not_to have_key(:material)
  end

  it "rejects unknown classifications and invalid catalog metadata without admitting arbitrary inferred values" do
    [
      source.sub("material :iron\n", "material :unknown\n"),
      source.sub("habitat :lake\n", "habitat :bar\n"),
      source.sub("tier :metalworking\n", "tier 2\n"),
      source.sub("rank 2", "rank 0"),
      source.sub('display "Basic"', 'display ""')
    ].each do |candidate|
      expect { Crucible::Source.new(contract.domain, candidate, grammar: contract.grammar) }.to raise_error(Crucible::Invalid)
    end
    expect { document.edit(remove: [[:material, :iron]]) }.to raise_error(Crucible::Invalid, /Missing classification/)
  end

  it "renames exactly one catalog namespace and every reference atomically" do
    updated = document.rename([:material, :iron], :ferrous)
    expect(updated.workspace.records[[:material, :ferrous]][:display]).to eq("Iron")
    expect(updated.workspace.records[[:item, :iron]][:material]).to eq(:ferrous)
    expect(updated.workspace.records[[:item, :ore]][:material]).to eq(:ferrous)
    expect(updated.workspace.records[[:item, :tin]][:material]).to eq(:tin)
    expect(updated.workspace.records[[:item, :iron]][:display]).to eq("Iron bars")
    expect(document.source).to eq(source)
  end

  it "reads numeric rank and labels from typed catalog references in queries" do
    catalog = views[:queries][:material_catalog]
    row = catalog[:rows].find { |entry| entry[:id] == [:item, :iron] }
    expect(row[:values].first(3)).to eq([:bar, "Metalworking", "Iron"])
    expect(catalog[:rows].first[:id]).to eq([:item, :coal])
    updated = document.set_field([:tier, :basic], :rank, 3)
    expect(views(updated)[:queries][:material_catalog][:rows].map { |entry| entry[:id] }).to eq(
      [[:item, :iron], [:item, :ore], [:item, :tin], [:item, :coal]])
    candidate = meta.sub("[:catalog, :tier, :rank]", "[:catalog, :tier, :unknown]")
    expect { Crucible::MetaSource.new(candidate) }.to raise_error(Crucible::Invalid)
  end

  it "audits present, missing, excluded and unspecified cells without treating blanks as missing" do
    matrix = views[:queries][:family_coverage][:matrix]
    expect(matrix[:columns].map { |column| column[:id] }).to eq(%i[ore bar weapon armor])
    by_row = matrix[:rows].map { |row| row[:id] }.zip(matrix[:cells]).to_h
    expect(by_row[:iron].map { |cell| cell[:status] }).to eq(%i[present present missing missing])
    expect(by_row[:copper].map { |cell| cell[:status] }).to eq(%i[missing missing missing missing])
    expect(by_row[:tin].map { |cell| cell[:status] }).to eq(%i[missing present not_applicable not_applicable])
    expect(matrix[:unclassified]).to eq(1)
    expect(matrix[:counts]).to eq(present: 3, missing: 7, not_applicable: 2)
    added = document.edit(insert: {[:item, :tin_sword] => {display: "Tin sword", tier: :basic, category: :weapon, material: :tin}})
    expect(views(added)[:queries][:family_coverage][:matrix][:counts][:unexpected]).to eq(1)
  end

  it "projects independent catalog declaration and classification choices through the language" do
    editor = Crucible::MetaDocument.new(meta).snapshot
    expect(editor[:choices][:global][:catalog_definitions]).to contain_exactly(":category", ":tier", ":material", ":habitat")
    expect(editor[:language][:contexts][:domain][:declarations][:catalog][:child]).to eq(:catalog)
    expect(editor[:language][:contexts][:definition][:declarations]).to have_key(:classification)
    expect(editor[:choices][:global][:expression_operators]).to include(":catalog")
    expect(editor[:choices][:global][:project_widgets]).to include(":classification_matrix", ":catalog_editor")
  end
end
