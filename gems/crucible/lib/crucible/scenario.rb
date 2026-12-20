# frozen_string_literal: true

module Crucible
  # A view-local experimental input contract, separate from the immutable
  # workspace. Each alternative overlays the same defaults, never another run.
  module Scenario
    MAX_PARAMETERS = 16
    MAX_ALTERNATIVES = 6
    MAX_SWEEPS = 4
    MAX_SWEEP_POINTS = 12
    MAX_TOTAL_POINTS = 24

    class Builder
      def initialize(domain)
        @domain = domain
        @parameters = {}
        @alternatives = {}
        @sweeps = {}
      end

      def parameter(name, type, default:, minimum: nil, maximum: nil)
        Query.identifier!(name)
        Query.identifier!(type)
        raise Invalid, "Duplicate parameter #{name}" if @parameters.key?(name)
        raise Invalid, "Too many scenario parameters" if @parameters.size >= MAX_PARAMETERS
        resolved = @domain.resolve_type(type)
        base = resolved.fetch(:base)
        raise Invalid, "Unsupported parameter type" unless QueryExpression.scalar?(base)
        bounds = {minimum: minimum, maximum: maximum}.compact
        unless bounds.empty? || (QueryExpression::NUMERIC.include?(base) &&
          bounds.values.all? { |value| @domain.check_value(value, {type: base}) && !QueryExpression.bounded(value).nil? })
          raise Invalid, "Invalid parameter bounds"
        end
        descriptor = {type: type, **bounds}
        effective_min = [resolved[:minimum], minimum].compact.max
        effective_max = [resolved[:maximum], maximum].compact.min
        if effective_min && effective_max && effective_min > effective_max
          raise Invalid, "Inverted parameter bounds"
        end
        validate_value!(name, descriptor, default)
        @parameters[name] = descriptor.merge(base: base, default: default)
      end

      def scenario(name, values:)
        Query.identifier!(name)
        raise Invalid, "Reserved scenario identity" if name == :baseline
        raise Invalid, "Duplicate scenario #{name}" if @alternatives.key?(name)
        raise Invalid, "Too many scenarios" if @alternatives.size >= MAX_ALTERNATIVES
        unless values.is_a?(Hash) && !values.empty? && values.keys.all? { |key| key.is_a?(Symbol) }
          raise Invalid, "Scenario requires parameter overrides"
        end
        @alternatives[name] = values
      end

      def sweep(name, parameter:, values:, based_on: :baseline)
        [name, parameter, based_on].each { |id| Query.identifier!(id) }
        raise Invalid, "Duplicate sweep #{name}" if @sweeps.key?(name)
        raise Invalid, "Too many parameter sweeps" if @sweeps.size >= MAX_SWEEPS
        unless values.is_a?(Array) && values.size.between?(2, MAX_SWEEP_POINTS)
          raise Invalid, "Sweep needs 2 to #{MAX_SWEEP_POINTS} values"
        end
        if @sweeps.values.sum { |sweep| sweep[:values].size } + values.size > MAX_TOTAL_POINTS
          raise Invalid, "Too many sweep points in view"
        end
        @sweeps[name] = {parameter: parameter, values: values, based_on: based_on}
      end

      def compile
        defaults = @parameters.transform_values { |descriptor| descriptor.fetch(:default) }
        alternatives = {baseline: defaults}
        @alternatives.each do |name, overrides|
          overrides.each do |key, value|
            descriptor = @parameters.fetch(key) { raise Invalid, "Unknown scenario parameter #{key}" }
            validate_value!(key, descriptor, value)
          end
          alternatives[name] = defaults.merge(overrides)
        end
        sweeps = @sweeps.to_h do |name, sweep|
          field = sweep[:parameter]
          descriptor = @parameters.fetch(field) { raise Invalid, "Unknown sweep parameter #{field}" }
          unless QueryExpression::NUMERIC.include?(descriptor[:base])
            raise Invalid, "Sweep parameter must be numeric"
          end
          anchor = alternatives.fetch(sweep[:based_on]) { raise Invalid, "Unknown sweep scenario #{sweep[:based_on]}" }
          sweep[:values].each { |value| validate_value!(field, descriptor, value) }
          unless sweep[:values].each_cons(2).all? { |a, b| a < b }
            raise Invalid, "Sweep values must increase strictly"
          end
          [name, sweep.merge(anchor: anchor, points: sweep[:values].map { |value| anchor.merge(field => value) })]
        end
        Crucible.freeze_tree({parameters: @parameters, alternatives: alternatives, sweeps: sweeps})
      end

      private

      def validate_value!(name, descriptor, value)
        unless @domain.check_value(value, descriptor) && !QueryExpression.bounded(value).nil?
          raise Invalid, "Invalid scenario parameter #{name}"
        end
      end
    end
  end
end
