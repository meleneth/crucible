# frozen_string_literal: true

module Crucible
  # Lab templates are declarative domain contracts plus independent reference
  # calculations, not claims about the current native game implementation.
  module Labs
    def self.names = %i[fairlanes rovlem].freeze

    def self.fetch(name)
      case name.to_sym
      when :fairlanes then fairlanes
      when :rovlem then rovlem
      else raise Invalid, "Unknown lab #{name}"
      end
    end

    def self.fairlanes
      Crucible.domain(:fairlanes) do
        semantic_type :probability, base: :decimal, minimum: 0, maximum: 1
        semantic_type :seconds, base: :decimal, minimum: 0
        semantic_type :positive_count, base: :integer, minimum: 1
        definition :skill do
          property :display, :string
          property :learn_chance, :probability
          property :base_effect, :integer
        end
        definition :monster do
          property :display, :string
          property :hp, :positive_count
          property :level, :positive_count
          relationship :known_skills, target: :skill, many: true
          operation :encounter, inputs: {seed: :integer}, outputs: {elapsed: :seconds}
        end
        definition :equipment_stat_policy do
          property :budget_cost, :positive_count
          property :allocation_yield, :positive_count
          property :combat_value_coefficient, :integer, minimum: 0
        end
        definition :material do
          property :display, :string
          property :duration_seconds, :seconds
          property :quantity, :positive_count
          property :experience, :integer, minimum: 0
        end
        definition :location do
          property :display, :string
          relationship :areas, target: :location, many: true, required: false, kind: :containment
          relationship :available, target: %i[monster material consumable], many: true, required: false, kind: :membership
          relationship :routes, target: :location, many: true, required: false, kind: :connection
        end
        definition :consumable do
          property :display, :string
          property :magnitude, :integer
          property :duration_seconds, :seconds, required: false
        end
      end
    end

    def self.rovlem
      Crucible.domain(:rovlem) do
        semantic_type :seconds, base: :decimal, minimum: 0
        semantic_type :positive_count, base: :integer, minimum: 1
        definition :item do
          property :display, :string
          property :sell_price, :decimal, minimum: 0
        end
        definition :skill do
          property :display, :string
          property :max_level, :positive_count
        end
        definition :action do
          relationship :skill, target: :skill
          relationship :output, target: :item
          relationship :input, target: :item, required: false
          property :input_quantity, :integer, minimum: 0
          property :output_quantity, :positive_count
          property :required_level, :positive_count
          property :duration_seconds, :seconds
          property :experience, :decimal, minimum: 0
        end
        definition :location do
          property :display, :string
          relationship :areas, target: :location, many: true, required: false, kind: :containment
          relationship :available, target: %i[action item], many: true, required: false, kind: :membership
          relationship :routes, target: :location, many: true, required: false, kind: :connection
        end
        definition :upgrade do
          property :cost, :decimal, minimum: 0
          property :speed_bonus, :decimal
          property :yield_bonus, :decimal
        end
      end
    end

    # Illustrative policy, not the actual Fairlanes C++ stacking implementation.
    def self.standard_modifiers
      Modifiers.pipeline do
        stage :base_flat, mode: :flat
        stage :increased, mode: :additive
        stage :more, mode: :multiplicative
        stage :minimum, mode: :clamp, minimum: 0
      end
    end

    # Deterministic steady-state rates; no offline simulation, RNG, inventory
    # scheduling or claim to reproduce Rovlem's original tick engine.
    def self.action_rates(duration_seconds:, output_quantity:, experience:, input_quantity: 0,
                          sell_price: 0, input_price: 0)
      duration = Modifiers.number(duration_seconds)
      output = Modifiers.number(output_quantity)
      xp = Modifiers.number(experience)
      input = Modifiers.number(input_quantity)
      sale = Modifiers.number(sell_price)
      cost = Modifiers.number(input_price)
      raise Invalid, "Duration must be positive" unless duration.positive?
      raise Invalid, "Invalid action amounts" unless output.positive? && [xp, input, sale, cost].all? { |v| v >= 0 }
      actions = 3600 / duration
      Crucible.freeze_tree({
        actions_per_hour: actions,
        output_per_hour: actions * output,
        input_per_hour: actions * input,
        experience_per_hour: actions * xp,
        net_value_per_hour: actions * (output * sale - input * cost)
      })
    end
  end
end
