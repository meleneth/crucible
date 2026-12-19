# frozen_string_literal: true
require "spec_helper"
require "crucible"

RSpec.describe "semantic world relationships" do
  let(:domain) do
    Crucible.domain(:world) do
      definition(:resource) { property :name, :string }
      definition(:actor) { property :name, :string }
      definition :placement do
        relationship :entity, target: %i[resource actor]
      end
      definition :place do
        relationship :contents, target: %i[place placement], many: true, kind: :containment
        relationship :routes, target: :place, many: true, kind: :connection
      end
      definition :collection do
        relationship :members, target: %i[actor resource], many: true, kind: :membership
      end
    end
  end

  let(:records) do
    {
      [:resource, :oak] => {name: "Oak"},
      [:actor, :wolf] => {name: "Wolf"},
      [:placement, :tree_one] => {entity: [:resource, :oak]},
      [:placement, :tree_two] => {entity: [:resource, :oak]},
      [:place, :forest] => {contents: [[:place, :clearing], [:placement, :tree_one]], routes: [:clearing]},
      [:place, :clearing] => {contents: [[:placement, :tree_two]], routes: [:forest]},
      [:collection, :wildlife] => {members: [[:actor, :wolf], [:resource, :oak]]}
    }
  end

  it "traverses nested places independently of cyclic routes" do
    world = Crucible::Workspace.new(domain, records)
    expect(world.reachable_from([:place, :forest], kind: :containment)).to eq(
      [[:place, :clearing], [:placement, :tree_one], [:placement, :tree_two]]
    )
    expect(world.reachable_from([:place, :forest], kind: :connection)).to eq([[:place, :clearing]])
    expect(world.references_to(:resource, :oak).map { |edge| edge[:source] }).to eq(
      [[:placement, :tree_one], [:placement, :tree_two], [:collection, :wildlife]]
    )
  end

  it "rejects containment cycles atomically" do
    world = Crucible::Workspace.new(domain, records)
    expect do
      world.transaction({[:place, :clearing] => {contents: [[:place, :forest]], routes: []}})
    end.to raise_error(Crucible::Invalid, /cycle/)
    expect(world.records).to eq(records)
  end

  it "rejects missing and wrong-type polymorphic references" do
    world = Crucible::Workspace.new(domain, records)
    expect do
      world.transaction({[:placement, :tree_one] => {entity: [:place, :forest]}})
    end.to raise_error(Crucible::Invalid)
    expect do
      world.transaction({[:resource, :oak] => nil})
    end.to raise_error(Crucible::Invalid)
  end

  it "adds locations to the Fairlanes and Rovlem world templates" do
    %i[fairlanes rovlem].each do |name|
      expect(Crucible::Labs.fetch(name).definition(:location)[:relationships][:routes][:kind]).to eq(:connection)
    end
  end
end
