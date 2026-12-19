# frozen_string_literal: true
require "spec_helper"
require "crucible"
require "crucible/source"

RSpec.describe Crucible::Source, "semantic identity operations" do
  let(:domain) do
    Crucible.domain(:world) do
      definition(:resource) { property :label, :symbol }
      definition(:actor) { property :label, :symbol }
      definition :location do
        relationship :resources, target: :resource, many: true
        relationship :featured, target: :resource
        relationship :contents, target: %i[resource actor], many: true,
          attributes: {weight: :integer}
        relationship :owner, target: %i[actor resource]
      end
    end
  end
  let(:text) do
    <<~RUBY
      # :oak remains a comment
      resource :oak do
        label :oak
      end
      resource :ash do
        label :ash
      end
      actor :oak do
        label :oak
      end
      location :forest do
        resources [:ash, :oak]
        featured :oak
        contents [
          {target: [:resource, :oak], attributes: {weight: 60}},
          {target: [:actor, :oak], attributes: {weight: 10}}
        ]
        owner [:actor, :oak]
      end
    RUBY
  end
  let(:document) { described_class.new(domain, text) }

  it "resolves unique typed members after reordering" do
    key = [:location, :forest]
    target = [:resource, :oak]
    address = document.member_address(key, :contents, target, :attributes, :weight)
    expect(document.edit({address => 75}).source).to eq(text.sub("weight: 60", "weight: 75"))
    contents = document.workspace.records[key][:contents]
    reordered = document.edit({[key, :contents] => contents.reverse})
    expect(reordered.member_address(key, :contents, target, :attributes, :weight)).to eq(
      [key, :contents, 1, :attributes, :weight])
  end

  it "refuses ambiguous or missing members" do
    key = [:location, :forest]
    duplicate = document.edit({[key, :resources] => [:oak, :oak]})
    expect { duplicate.member_address(key, :resources, [:resource, :oak]) }.to raise_error(Crucible::Invalid)
    expect { document.member_address(key, :resources, [:resource, :missing]) }.to raise_error(Crucible::Invalid)
  end

  it "renames only the declaration and typed references" do
    renamed = document.rename([:resource, :oak], :ancient_oak)
    expected = text.sub("resource :oak do", "resource :ancient_oak do")
      .sub("resources [:ash, :oak]", "resources [:ash, :ancient_oak]")
      .sub("featured :oak", "featured :ancient_oak")
      .sub("[:resource, :oak]", "[:resource, :ancient_oak]")
    expect(renamed.source).to eq(expected)
    expect(renamed.workspace.records[[:resource, :ancient_oak]][:label]).to eq(:oak)
    expect(renamed.workspace.records).to have_key([:actor, :oak])
    expect(renamed.workspace.references_to(:resource, :ancient_oak).size).to eq(3)
    expect(document.source).to eq(text)
  end

  it "rejects collisions and stale revisions" do
    expect { document.rename([:resource, :oak], :ash) }.to raise_error(Crucible::Invalid)
    expect { document.rename([:resource, :oak], :new, expected_revision: "stale") }.to raise_error(Crucible::Invalid)
  end
end
