# frozen_string_literal: true
require "spec_helper"
require "crucible"
require "crucible/source"

RSpec.describe Crucible::MetaSource do
  let(:source) { Crucible::Labs.rovlem_meta_source }

  it "compiles the starter to equivalent trusted contracts" do
    contract = described_class.new(source)
    domain = Crucible::Labs.rovlem_progression
    expect(contract.domain.schema).to eq(domain.schema)
    expect(contract.grammar.declarations).to eq(Crucible::Labs.rovlem_progression_grammar(domain).declarations)
    expect(contract.workbench.schema).to eq(Crucible::Labs.rovlem_progression_workbench(domain).schema)
    doc = Crucible::Source.new(contract.domain, Crucible::Labs.rovlem_compact_source, grammar: contract.grammar)
    expect(doc.workspace.records).not_to be_empty
  end

  it "compiles independent domains and differently named projections" do
    %i[custom fairlanes].each do |name|
      contract = described_class.new(Crucible::Labs.public_send("#{name}_meta_source"))
      doc = Crucible::Source.new(contract.domain, "", grammar: contract.grammar)
      expect(contract.domain.schema[:name]).to eq(name)
      expect(contract.workbench.snapshot(doc, catalog: true)[:views].keys).not_to be_empty
    end
  end

  it "rejects executable Ruby even inside allowed declarations or arguments" do
    [
      source + "\nsystem('echo forbidden')",
      source.sub("property :display, :string", "Kernel.system('echo forbidden')"),
      source.sub("property :display, :string", "property :display, File.read('secret')"),
      source.sub("property :display, :string", "instance_eval { 1 }"),
      source.sub("definition :item do", "definition :item do |x|"),
      source.sub("minimum: 1", "minimum: 1, **{}"),
      source.sub("minimum: 1", "minimum: 1, minimum: 2")
    ].each { |input| expect { described_class.new(input) }.to raise_error(Crucible::Invalid) }
  end

  it "rejects cross-contract references and malformed sections" do
    [
      source.sub("focus :item", "focus :nonexistent"),
      source.sub("into: :inputs", "into: :nonexistent"),
      source.sub("projection: :production", "projection: :nonexistent"),
      source + "\nvocabulary do\nend\n",
      source.sub("classification :category", "classification :category, catalog: :missing")
    ].each { |input| expect { described_class.new(input) }.to raise_error(Crucible::Invalid) }
  end
end

