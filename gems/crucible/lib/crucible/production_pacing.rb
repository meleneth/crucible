# frozen_string_literal: true

module Crucible
  # An explicitly conservative timing model of the expanded bill of materials.
  # All procurement is sequential, then production stages follow planner order.
  # Only identical batches within a stage may use independent parallel lanes.
  # No gate unlock time, queue contention, transport or global optimizer.
  module ProductionPacing
    MAX_CAPACITY = 10_000

    def self.project(spec, workspace, external:, steps:, gates:, complete:)
      acquisitions = external.map do |row|
        rate = numeric(workspace.records.fetch(row[:id])[spec[:acquisition_field]], zero: true)
        {id: row[:id], quantity: row[:quantity], seconds_per_unit: rate,
          seconds: rate.nil? ? nil : QueryExpression.bounded(rate * row[:quantity])}
      end
      stages = steps.map.with_index do |step, index|
        fields = workspace.records.fetch(step[:process])
        # Serial execution is the explicit default when capacity isn't supplied.
        capacity = fields.fetch(spec[:capacity_field], 1)
        capacity = nil unless capacity.is_a?(Integer) && capacity.between?(1, MAX_CAPACITY)
        duration = numeric(fields[spec[:duration_field]], zero: false)
        waves = (step[:batches] + capacity - 1) / capacity if capacity
        seconds = QueryExpression.bounded(waves * duration) if waves && duration
        {index: index, process: step[:process], batches: step[:batches],
          capacity: capacity, waves: waves, seconds_per_batch: duration, seconds: seconds}
      end
      acquisition_seconds = complete ? total(acquisitions) : nil
      stage_seconds = complete ? total(stages) : nil
      elapsed = if !acquisition_seconds.nil? && !stage_seconds.nil?
        QueryExpression.bounded(acquisition_seconds + stage_seconds)
      end
      loads = acquisitions.map { |row| {kind: :acquisition, id: row[:id], seconds: row[:seconds]} }
      stages.group_by { |row| row[:process] }.each do |process, rows|
        loads << {kind: :production, id: process, seconds: total(rows)}
      end
      loads.sort_by! { |row| [row[:seconds].nil? ? 1 : 0, -(row[:seconds] || 0), row[:kind].to_s, *row[:id].map(&:to_s)] }
      loads.each do |row|
        row[:share] = row[:seconds].fdiv(elapsed) if elapsed && elapsed.positive? && !row[:seconds].nil?
      end
      timing_status = if !complete
        :unresolved
      elsif elapsed.nil?
        :unknown
      else
        :estimated
      end
      gate_status = if !complete
        :unresolved
      elsif gates.all? { |gate| gate[:reachable] }
        :reachable
      else
        :blocked
      end
      Crucible.freeze_tree({status: timing_status, gate_status: gate_status,
        acquisitions: acquisitions, stages: stages, bottlenecks: loads,
        acquisition_seconds: acquisition_seconds, production_elapsed_seconds: stage_seconds,
        modeled_elapsed_seconds: elapsed,
        units_per_hour: elapsed && elapsed.positive? ? QueryExpression.bounded(spec[:quantity].fdiv(elapsed) * 3600) : nil})
    end

    def self.total(rows)
      QueryExpression.reduce(:sum, rows.map { |row| row[:seconds] })
    end

    def self.numeric(value, zero:)
      return nil unless value.is_a?(Numeric) && value.real? && value.finite?
      return nil unless (zero ? value >= 0 : value > 0)
      QueryExpression.bounded(value)
    end
    private_class_method :total, :numeric
  end
end
