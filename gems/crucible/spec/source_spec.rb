# frozen_string_literal: true
require "spec_helper"
require "crucible"
require "crucible/source"

RSpec.describe Crucible::Source do
  let(:domain) do
    Crucible.domain(:fixture) do
      definition(:resource) { property :display, :string }
      definition :location do
        property :display, :string
        relationship :resources, target: :resource, many: true, kind: :membership,
          attributes: {weight: {type: :integer, minimum: 0}}
      end
    end
  end
  let(:text) do
    <<~RUBY
      # café: authored world
      resource :oak do
        display "Oak"
      end

      location :woodland do
        display "Woodland" # keep me
        resources [{target: :oak, attributes: {weight: 60}}]
      end
    RUBY
  end

  it "projects source without evaluating Ruby and preserves unchanged bytes" do
    original = described_class.new(domain, text)
    updated = original.edit({[[:resource, :oak], :display] => "Ancient oak"})
    expect(updated.source).to eq(text.sub('"Oak"', '"Ancient oak"'))
    expect(updated.workspace.records[[:resource, :oak]][:display]).to eq("Ancient oak")
    expect(original.source).to eq(text)
  end

  it "applies multiple edits atomically using byte offsets" do
    original = described_class.new(domain, text)
    edited = original.edit({
      [[:resource, :oak], :display] => "Tree",
      [[:location, :woodland], :display] => "Forest"
    })
    expect(edited.source).to eq(text.sub('"Oak"', '"Tree"').sub('"Woodland"', '"Forest"'))
    expect { edited.edit({}, expected_revision: original.revision) }.to raise_error(Crucible::Invalid)
  end

  it "rejects invalid relationships and leaves the original untouched" do
    original = described_class.new(domain, text)
    expect do
      original.edit({[[:location, :woodland], :resources] => [{target: :missing, attributes: {weight: 1}}]})
    end.to raise_error(Crucible::Invalid)
    expect(original.source).to eq(text)
  end

  it "rejects arbitrary calls and duplicate declarations" do
    expect { described_class.new(domain, text.sub('"Oak"', 'system("false")')) }.to raise_error(Crucible::Invalid)
    expect { described_class.new(domain, text + text) }.to raise_error(Crucible::Invalid)
  end
end
