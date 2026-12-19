# frozen_string_literal: true
require "spec_helper"
require "crucible"

RSpec.describe "weighted world relationships" do
  let(:domain) do
    Crucible.domain(:world) do
      definition(:resource) { property :display, :string }
      definition :location do
        relationship :resources, target: :resource, many: true, kind: :membership,
          attributes: {weight: {type: :decimal, minimum: 0}, quantity: {type: :integer, minimum: 1}}
        relationship :routes, target: :location, many: true, kind: :connection,
          attributes: {seconds: {type: :decimal, minimum: 0}}
      end
    end
  end

  let(:records) do
    {
      [:resource, :oak] => {display: "Oak"},
      [:resource, :ash] => {display: "Ash"},
      [:location, :forest] => {
        resources: [{target: :oak, attributes: {weight: 3, quantity: 2}},
                    {target: :ash, attributes: {weight: 1, quantity: 1}}],
        routes: [{target: :town, attributes: {seconds: 30}}]
      },
      [:location, :town] => {resources: [], routes: []}
    }
  end

  it "projects typed attributes and derives an exact weighted pool" do
    workspace = Crucible::Workspace.new(domain, records)
    edges = workspace.edges_from([:location, :forest], kind: :membership)
    pool = Crucible::WeightedPool.from_edges(edges)
    expect(pool.probabilities).to eq({[:resource, :oak] => Rational(3, 4), [:resource, :ash] => Rational(1, 4)})
    expect(pool.expected_draws([:resource, :ash])).to eq(4)
    expect(pool.chance_within([:resource, :ash], 2)).to eq(Rational(7, 16))
    expect(workspace.edges_from([:location, :forest], kind: :connection).first[:attributes]).to eq({seconds: 30})
  end

  it "rejects invalid edge attributes without mutating snapshots" do
    workspace = Crucible::Workspace.new(domain, records)
    expect do
      workspace.transaction({[:location, :forest] => {resources: [{target: :oak, attributes: {weight: -1, quantity: 2}}], routes: []}})
    end.to raise_error(Crucible::Invalid)
    expect(workspace.records).to eq(records)
  end

  it "replays seeded weighted draws and excludes zero-weight entries" do
    pool = Crucible::WeightedPool.new({oak: 3, ash: 1, dead: 0})
    a = Random.new(17)
    b = Random.new(17)
    first = 100.times.map { pool.draw(rng: a) }
    expect(first).to eq(100.times.map { pool.draw(rng: b) })
    expect(first).not_to include(:dead)
    expect(pool.expected_draws(:dead)).to be_nil
    expect { Crucible::WeightedPool.new({dead: 0}) }.to raise_error(Crucible::Invalid)
  end
end
