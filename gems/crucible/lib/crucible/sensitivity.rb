# frozen_string_literal: true

module Crucible
  # Finite, one-parameter sensitivity. Values, absolute differences and
  # secant slopes all derive from the same typed query summaries.
  module Sensitivity
    def self.project(id, spec, aggregates)
      metrics = [{kind: :count, name: :count, label: "Matching records", type: :integer}] +
        aggregates.map { |aggregate| aggregate.slice(:name, :label, :type).merge(kind: :aggregate) }
      anchor = summary_values(yield(spec[:anchor]))
      previous_values = nil
      previous_x = nil
      points = spec[:points].map do |parameters|
        x = parameters.fetch(spec[:parameter])
        values = summary_values(yield(parameters))
        delta = values.zip(anchor).map { |current, initial| difference(current, initial) }
        slope = values.each_with_index.map do |current, index|
          change = difference(current, previous_values && previous_values[index])
          QueryExpression.bounded(change.fdiv(x - previous_x)) unless change.nil? || previous_x.nil?
        end
        previous_x = x
        previous_values = values
        {value: x, outputs: values, delta: delta, slope: slope}
      end
      Crucible.freeze_tree({id: id, parameter: spec[:parameter], based_on: spec[:based_on],
        anchor_parameters: spec[:anchor], anchor_outputs: anchor, metrics: metrics, points: points})
    end

    def self.summary_values(summary)
      [summary.fetch(:count), *summary.fetch(:totals)]
    end

    def self.difference(a, b)
      return nil unless a.is_a?(Numeric) && b.is_a?(Numeric)
      QueryExpression.bounded(a - b)
    end
    private_class_method :summary_values, :difference
  end
end
