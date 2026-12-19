# frozen_string_literal: true

module Crucible
  # Exact rational arithmetic for authored decimal rates. Stage order is explicit.
  module Modifiers
    MODES = %i[flat additive multiplicative clamp round].freeze

    def self.number(value)
      case value
      when Integer, Rational then value.to_r
      when Float
        raise Invalid, "Non-finite number" unless value.finite?
        Rational(value.to_s)
      when String
        raise Invalid, "Expected decimal or fraction" unless /\A[+-]?(?:\d+(?:\.\d+)?|\d+\/\d+)\z/.match?(value)
        Rational(value)
      else raise Invalid, "Expected numeric value"
      end
    rescue ZeroDivisionError, ArgumentError => e
      raise Invalid, e.message
    end

    def self.pipeline(&block)
      builder = Builder.new
      builder.instance_eval(&block)
      Pipeline.new(builder.stages)
    end

    class Builder
      attr_reader :stages

      def initialize
        @stages = []
      end

      def stage(name, mode:, **options)
        name = name.to_sym
        raise Invalid, "Duplicate stage #{name}" if stages.any? { |s| s[:name] == name }
        raise Invalid, "Unknown mode #{mode}" unless MODES.include?(mode)
        allowed = {flat: [], additive: [], multiplicative: [], clamp: %i[minimum maximum], round: [:method]}.fetch(mode)
        raise Invalid, "Unexpected stage options" unless (options.keys - allowed).empty?
        if mode == :clamp
          options = options.transform_values { |v| Modifiers.number(v) }
          raise Invalid, "Reversed bounds" if options.key?(:minimum) && options.key?(:maximum) && options[:minimum] > options[:maximum]
        elsif mode == :round
          raise Invalid, "Unknown rounding" unless %i[floor ceil nearest truncate].include?(options[:method])
        end
        stages << {name: name, mode: mode, **options}
      end
    end

    class Pipeline
      attr_reader :stages

      def initialize(stages)
        @stages = Crucible.freeze_tree(stages)
        freeze
      end

      # Each modifier has a unique identity, stage, and amount. Percentages are
      # fractional rates (0.2 means +20%). No implicit duration/condition policy.
      def evaluate(base, modifiers = [])
        value = Modifiers.number(base)
        grouped = {}
        ids = {}
        modifiers.each do |modifier|
          unless modifier.is_a?(Hash) && modifier.keys.sort == %i[amount id stage]
            raise Invalid, "Modifier requires id, stage and amount"
          end
          id = modifier[:id]
          raise Invalid, "Invalid modifier identity" unless id.is_a?(Symbol) || id.is_a?(String)
          raise Invalid, "Duplicate modifier #{id}" if ids.key?(id.to_s)
          ids[id.to_s] = true
          stage = stages.find { |s| s[:name] == modifier[:stage] }
          raise Invalid, "Unknown modifier stage" unless stage
          raise Invalid, "Stage does not accept modifiers" unless %i[flat additive multiplicative].include?(stage[:mode])
          amount = Modifiers.number(modifier[:amount])
          raise Invalid, "Negative multiplier" if stage[:mode] == :multiplicative && amount < -1
          (grouped[stage[:name]] ||= []) << {id: id, amount: amount}
        end
        trace = stages.map do |stage|
          before = value
          entries = (grouped[stage[:name]] || []).sort_by { |entry| entry[:id].to_s }
          amounts = entries.map { |entry| entry[:amount] }
          value = case stage[:mode]
          when :flat then value + amounts.sum
          when :additive then value * (1 + amounts.sum)
          when :multiplicative then amounts.reduce(value) { |v, amount| v * (1 + amount) }
          when :clamp
            v = value
            v = [v, stage[:minimum]].max if stage.key?(:minimum)
            v = [v, stage[:maximum]].min if stage.key?(:maximum)
            v
          when :round
            method = {floor: :floor, ceil: :ceil, nearest: :round, truncate: :truncate}.fetch(stage[:method])
            value.public_send(method).to_r
          end
          {stage: stage[:name], mode: stage[:mode], before: before, after: value, modifiers: entries}
        end
        Crucible.freeze_tree({value: value, trace: trace})
      end
    end
  end
end
