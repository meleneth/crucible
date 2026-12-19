# frozen_string_literal: true

module Crucible
  # Independent draws with replacement; weights are exact nonnegative rationals.
  class WeightedPool
    attr_reader :weights, :total

    def initialize(weights)
      raise Invalid, "Expected nonempty weight map" unless weights.is_a?(Hash) && !weights.empty?
      @weights = Crucible.freeze_tree(weights.to_h { |key, value| [key, Modifiers.number(value)] })
      raise Invalid, "Negative weight" if @weights.values.any?(&:negative?)
      @total = @weights.values.sum
      raise Invalid, "Pool has no positive weights" unless total.positive?
      freeze
    end

    def probabilities
      Crucible.freeze_tree(weights.transform_values { |weight| weight / total })
    end

    def expected_draws(key)
      chance = probabilities.fetch(key) { raise Invalid, "Unknown pool entry" }
      chance.zero? ? nil : 1 / chance
    end

    def chance_within(key, draws)
      raise Invalid, "Expected nonnegative integer draws" unless draws.is_a?(Integer) && draws >= 0
      chance = probabilities.fetch(key) { raise Invalid, "Unknown pool entry" }
      1 - (1 - chance)**draws
    end

    # Seeded callers own RNG state. Integer tickets avoid floating-point bias.
    def draw(rng:)
      denominator = weights.values.map(&:denominator).reduce(1, :lcm)
      ticket = rng.rand((total * denominator).to_i)
      weights.each do |key, weight|
        ticket -= (weight * denominator).to_i
        return key if ticket.negative?
      end
      raise Invalid, "Random source returned invalid ticket"
    end

    # Aggregate repeated targets from an attributed relationship.
    def self.from_edges(edges, weight: :weight)
      totals = Hash.new(0)
      edges.each do |edge|
        amount = Modifiers.number(edge.fetch(:attributes).fetch(weight))
        raise Invalid, "Negative weight" if amount.negative?
        totals[edge.fetch(:target)] += amount
      end
      new(totals)
    end
  end
end
