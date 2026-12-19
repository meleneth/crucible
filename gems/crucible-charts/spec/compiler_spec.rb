# frozen_string_literal: true
require "spec_helper"
require "crucible/charts"

RSpec.describe Crucible::Charts do
  it "compiles linked charts to data-only JSON" do
    spec = described_class.define(:balance) do
      dataset :runs, dimensions: {cost: :quantitative, damage: :quantitative}
      chart :efficiency, dataset: :runs do
        scatter x: :cost, y: :damage
        selection :chosen
      end
      chart :distribution, dataset: :runs do
        histogram x: :damage
        filter_by :chosen
      end
    end
    expect(spec["version"]).to eq(1)
    expect(spec["charts"]["distribution"]["filters"]).to eq(["chosen"])
    expect(JSON.parse(JSON.generate(spec))).to eq(spec)
  end

  it "rejects unresolved fields and selections" do
    expect do
      described_class.define(:bad) do
        dataset :runs, dimensions: {cost: :quantitative}
        chart(:broken, dataset: :runs) { line x: :cost, y: :missing }
      end
    end.to raise_error(described_class::Invalid)
    expect do
      described_class.define(:bad) do
        dataset :runs, dimensions: {cost: :quantitative}
        chart(:broken, dataset: :runs) { histogram x: :cost; filter_by :missing }
      end
    end.to raise_error(described_class::Invalid)
  end
end
