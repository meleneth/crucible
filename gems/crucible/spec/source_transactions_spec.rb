# frozen_string_literal: true
require "spec_helper"
require "crucible"
require "crucible/source"

RSpec.describe Crucible::Source, "nested and structural transactions" do
  let(:domain) do
    Crucible.domain(:world) do
      definition(:resource) { property :display, :string }
      definition :location do
        relationship :resources, target: :resource, many: true, kind: :membership,
          attributes: {weight: {type: :integer, minimum: 0}}
      end
    end
  end
  let(:text) do
    <<~RUBY
      # authored café
      resource :oak do
        display "Oak"
      end
      location :forest do
        resources [
          {target: :oak, attributes: {weight: 60}} # preserve this
        ]
      end
    RUBY
  end
  let(:document) { described_class.new(domain, text) }
  let(:weight) { [[:location, :forest], :resources, 0, :attributes, :weight] }

  it "patches only the nested numeric literal" do
    updated = document.edit({weight => 75})
    expect(updated.source).to eq(text.sub("weight: 60", "weight: 75"))
    expect(updated.workspace.edges_from([:location, :forest]).first[:attributes][:weight]).to eq(75)
    expect(document.source).to eq(text)
  end

  it "inserts a definition and updates its references in one transaction" do
    updated = document.edit({[[:location, :forest], :resources, 0, :target] => :ash},
      insert: {[:resource, :ash] => {display: "Ash"}})
    expect(updated.workspace.records[[:resource, :ash]]).to eq({display: "Ash"})
    expect(updated.workspace.edges_from([:location, :forest]).first[:target]).to eq([:resource, :ash])
  end

  it "deletes definitions only if the final document is valid" do
    expect { document.edit(remove: [[:resource, :oak]]) }.to raise_error(Crucible::Invalid)
    updated = document.edit({[[:location, :forest], :resources] => []}, remove: [[:resource, :oak]])
    expect(updated.workspace.records.keys).to eq([[:location, :forest]])
    expect(updated.source).to start_with("# authored café\n")
  end

  it "rejects overlapping edits and stale revisions" do
    expect do
      document.edit({weight => 75, [[:location, :forest], :resources] => []})
    end.to raise_error(Crucible::Invalid, /Overlapping/)
    expect do
      document.edit({weight => 75}, expected_revision: "wrong")
    end.to raise_error(Crucible::Invalid, /Stale/)
  end

  it "rejects invalid nested values without changing source" do
    expect { document.edit({weight => -1}) }.to raise_error(Crucible::Invalid)
    expect(document.source).to eq(text)
  end

  it "inserts and removes optional canonical fields without rewriting neighboring source" do
    custom = Crucible.domain(:custom) do
      definition :resource do
        property :display, :string
        property :note, :string, required: false
        relationship :peer, target: :resource, required: false
        relationship :neighbors, target: :resource, many: true, required: false
      end
    end
    text = "resource :oak do\n  display \"Oak\" # keep\nend\n"
    doc = described_class.new(custom, text)
    key = [:resource, :oak]
    expect(doc.single_editor(key, :peer)).to include(writable: true, member: nil)
    expect(doc.member_editor(key, :neighbors)[:mode]).to eq(:literal)
    updated = doc.set_field(key, :note, "here").set_field(key, :peer, :oak)
    updated = updated.replace_members(key, :neighbors, members: [{insert: :oak}])
    expect(updated.workspace.records[key]).to include(note: "here", peer: :oak, neighbors: [:oak])
    expect(updated.source).to include('display "Oak" # keep')
    expect(updated.unset_field(key, :note).workspace.records[key]).not_to have_key(:note)
    expect { updated.unset_field(key, :display) }.to raise_error(Crucible::Invalid)
    expect(doc.source).to eq(text)
  end
end
