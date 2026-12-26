# frozen_string_literal: true

module Crucible
  # Reusable read projections over literal values, not a substitute for the
  # native game compiler or procedural execution.
  module NativeAffordances
    def self.number?(value)
      value.is_a?(Numeric) && value.real? && value.finite? && value.abs <= NativeFormula::MAX_MAGNITUDE
    end

    def self.field(view, value)
      case view
      when :weights
        return unless value.is_a?(Hash) && value.values.all? { |weight| number?(weight) && weight >= 0 }
        total = value.values.sum
        {kind: :weights, total: total, rows: value.map { |key, weight| {label: key.to_s, weight: weight,
          fraction: total.positive? ? weight.fdiv(total) : 0.0} }}
      when :dialogue
        return unless value.is_a?(Array) && value.all? { |node| node.is_a?(Hash) && node[:id].is_a?(Symbol) }
        ids = value.map { |node| node[:id] }
        return unless ids.uniq == ids
        nodes = value.map { |node| {id: node[:id], label: node[:speaker] || node[:id].to_s, text: node[:text]} }
        edges = value.flat_map do |node|
          choices = node.fetch(:choices, [])
          return unless choices.is_a?(Array) && choices.all? { |choice| choice.is_a?(Hash) }
          choices.filter_map do |choice|
            target = choice[:next]
            next unless target.is_a?(Symbol)
            {source: node[:id], target: target, label: choice[:label], event: choice[:event], external: !ids.include?(target)}
          end
        end
        {kind: :dialogue, nodes: nodes, edges: edges}
      when :path
        return unless value.is_a?(Array) && !value.empty?
        origin = [0, 0]
        elapsed = 0
        segments = value.map do |segment|
          return unless segment.is_a?(Hash) && number?(segment[:seconds]) && segment[:seconds].positive?
          controls = segment.values_at(:control1, :control2, :to)
          return unless controls.all? { |point| point.is_a?(Array) && point.size == 2 && point.all? { |n| number?(n) } }
          points = [origin, *controls.map { |point| origin.zip(point).map(&:sum) }]
          samples = (0..24).map do |step|
            t = step.fdiv(24)
            (0..1).map do |axis|
              (1 - t)**3 * points[0][axis] + 3 * (1 - t)**2 * t * points[1][axis] +
                3 * (1 - t) * t**2 * points[2][axis] + t**3 * points[3][axis]
            end
          end
          row = {start_seconds: elapsed, seconds: segment[:seconds], controls: points, points: samples}
          elapsed += segment[:seconds]
          origin = points.last
          row
        end
        {kind: :path, segments: segments, seconds: elapsed}
      end
    end

    def self.analyses(specs, records)
      specs.flat_map do |name, spec|
        selected = records.select { |(type, _), _| spec[:records].include?(type) }
        case spec[:kind]
        when :timeline
          rows = selected.filter_map do |key, record|
            start = record[spec[:fields][:start]]
            finish = spec[:fields][:finish] ? record[spec[:fields][:finish]] : start
            next unless number?(start) && number?(finish) && finish >= start
            {id: key, label: record[spec[:fields][:label]] || key.last, start: start, finish: finish}
          end.sort_by { |row| [row[:start], row[:id].map(&:to_s)] }
          [{name: name, kind: :timeline, unit: spec[:unit], rows: rows}]
        when :capped_linear
          selected.filter_map do |key, record|
            terms = spec[:fields].to_h { |role, field| [role, record.fetch(field, spec[:defaults][role])] }
            next unless terms.values.all? { |value| number?(value) && value.is_a?(Integer) }
            next unless terms[:denominator].positive? && terms[:cap] >= 0
            points = spec[:samples].map do |stat|
              # C++ truncates signed integer division toward zero.
              bonus = (stat * terms[:numerator]).abs.div(terms[:denominator])
              bonus = -bonus if terms[:numerator].negative?
              {x: stat, y: [0, terms[:base] + bonus.clamp(0, terms[:cap])].max}
            end
            {name: name, id: key, kind: :curve, unit: spec[:unit], points: points}
          end
        end
      end
    end
  end
end
