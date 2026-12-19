# frozen_string_literal: true
require "spec_helper"
require "crucible"

RSpec.describe Crucible::Modifiers do
  it "distinguishes additive and multiplicative percentages exactly" do
    pipeline = Crucible::Labs.standard_modifiers
    buffs = [{id: :a, stage: :increased, amount: "0.2"}, {id: :b, stage: :increased, amount: "0.2"}]
    expect(pipeline.evaluate(100, buffs)[:value]).to eq(140)
    buffs = buffs.map { |b| b.merge(stage: :more) }
    expect(pipeline.evaluate(100, buffs)[:value]).to eq(144)
    expect(pipeline.evaluate(100, buffs.reverse)).to eq(pipeline.evaluate(100, buffs))
  end

  it "preserves stage ordering, caps, rounding and trace" do
    pipeline = described_class.pipeline do
      stage :flat, mode: :flat
      stage :bonus, mode: :additive
      stage :cap, mode: :clamp, maximum: 131
      stage :round, mode: :round, method: :floor
    end
    result = pipeline.evaluate(100, [{id: :a, stage: :flat, amount: 10}, {id: :b, stage: :bonus, amount: "0.2"}])
    expect(result[:trace].map { |s| s[:after] }).to eq([110, 132, 131, 131])
    expect(result[:value]).to eq(131)
  end

  it "rejects unknown stages, duplicate ids and nonfinite numbers" do
    pipeline = Crucible::Labs.standard_modifiers
    buff = {id: :a, stage: :more, amount: "0.2"}
    expect { pipeline.evaluate(100, [buff, buff]) }.to raise_error(Crucible::Invalid)
    expect { pipeline.evaluate(100, [buff.merge(stage: :unknown)]) }.to raise_error(Crucible::Invalid)
    expect { pipeline.evaluate(Float::NAN) }.to raise_error(Crucible::Invalid)
  end
end

RSpec.describe Crucible::Labs do
  it "offers distinct reusable lab contracts" do
    expect(described_class.fetch(:fairlanes).definition(:monster)[:properties]).to have_key(:hp)
    expect(described_class.fetch(:rovlem).definition(:action)[:relationships]).to have_key(:output)
  end

  it "computes exact idle rates and input opportunity costs" do
    rates = described_class.action_rates(duration_seconds: 4, output_quantity: 2, experience: 5,
                                       input_quantity: 1, sell_price: 3, input_price: 2)
    expect(rates).to include(actions_per_hour: 900, output_per_hour: 1800,
                             input_per_hour: 900, experience_per_hour: 4500, net_value_per_hour: 3600)
    expect { described_class.action_rates(duration_seconds: 0, output_quantity: 1, experience: 1) }.to raise_error(Crucible::Invalid)
  end
end
