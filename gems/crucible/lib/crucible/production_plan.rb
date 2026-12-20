# frozen_string_literal: true
require_relative "production_pacing"

module Crucible
  # Deterministic, discrete batch expansion over the same typed dependency
  # graph as the progression audit. Never edits inventory or workspace records.
  module ProductionPlan
    MAX_PLANS = 8
    MAX_CHOICES = 64
    MAX_DEPTH = 48
    MAX_STEPS = 4096
    MAX_QUANTITY = 1_000_000_000
    CONSUMED = %i[consumes cost].freeze
    GATES = %i[requires capability].freeze

    def self.identity!(id)
      unless id.is_a?(Array) && id.size == 2
        raise Invalid, "Expected typed plan identity [definition, identity]"
      end
      id.each { |part| Query.identifier!(part) }
      id
    end

    def self.quantity!(value)
      unless value.is_a?(Integer) && value.positive? && value <= MAX_QUANTITY
        raise Invalid, "Expected positive whole plan quantity up to #{MAX_QUANTITY}"
      end
      value
    end

    class Builder
      def initialize(domain, projection, target:, quantity:, quantity_attribute: :quantity, duration_field: :duration_seconds, value_field: :unit_value, acquisition_field: :acquisition_seconds, capacity_field: :parallel_batches)
        @domain = domain
        @view = domain.dependency_view(projection)
        @target = ProductionPlan.identity!(target)
        unless @view[:focus].include?(@target.first)
          raise Invalid, "Plan target must be a focus definition"
        end
        @quantity = ProductionPlan.quantity!(quantity)
        @quantity_attribute = Query.identifier!(quantity_attribute)
        @duration_field = Query.identifier!(duration_field)
        @value_field = Query.identifier!(value_field)
        @acquisition_field = Query.identifier!(acquisition_field)
        @capacity_field = Query.identifier!(capacity_field)
        @recipes = {}
        @external = []
      end

      def recipe(target, using:)
        resource!(target)
        ProductionPlan.identity!(using)
        unless @view[:processes].include?(using.first)
          raise Invalid, "Plan recipe must be a process definition"
        end
        raise Invalid, "Duplicate plan resource override" if @recipes.key?(target) || @external.include?(target)
        limit!
        @recipes[target] = using
      end

      def external(target)
        resource!(target)
        raise Invalid, "Duplicate plan resource override" if @recipes.key?(target) || @external.include?(target)
        limit!
        @external << target
      end

      def compile
        Crucible.freeze_tree({target: @target, quantity: @quantity, quantity_attribute: @quantity_attribute,
          duration_field: @duration_field, value_field: @value_field, acquisition_field: @acquisition_field, capacity_field: @capacity_field, recipes: @recipes.map { |target, process| {target: target, process: process} }, external: @external})
      end

      private

      def resource!(target)
        ProductionPlan.identity!(target)
        @domain.definition(target.first)
        raise Invalid, "Plan resource cannot be a process" if @view[:processes].include?(target.first)
      end

      def limit!
        raise Invalid, "Too many plan resource overrides" if @recipes.size + @external.size >= MAX_CHOICES
      end
    end

    class Expansion
      class Unresolved < StandardError; end

      def initialize(spec, graph, reachable:)
        @spec, @graph = spec, graph
        @reachable = reachable.to_h { |id| [id, true] }
        @recipes = spec[:recipes].to_h { |choice| [choice[:target], choice[:process]] }
        @stock = Hash.new(0)
        @external = Hash.new(0)
        @steps = []
        @diagnostics = []
        @gate_groups = {}
        @visits = 0
      end

      def run
        complete = true
        begin
          demand(@spec[:target], @spec[:quantity], [])
        rescue Unresolved
          complete = false
        end
        seconds = if complete && @steps.all? { |step| !step[:seconds].nil? }
          QueryExpression.bounded(@steps.sum { |step| step[:seconds] })
        end
        external = quantities(@external).map do |row|
          unit = @graph.workspace.records.fetch(row[:id])[@spec[:value_field]]
          unit = nil unless unit.is_a?(Numeric) && unit.real? && unit.finite? && unit >= 0
          unit = QueryExpression.bounded(unit)
          row.merge(unit_value: unit, value: unit.nil? ? nil : QueryExpression.bounded(unit * row[:quantity]))
        end
        external_value = QueryExpression.reduce(:sum, external.map { |row| row[:value] }) if complete
        pacing = ProductionPacing.project(@spec, @graph.workspace, external: external, steps: @steps,
          gates: @gate_groups.values, complete: complete)
        # Acquisition timing is separate from batch work and external value.
        Crucible.freeze_tree({target: @spec[:target], quantity: @spec[:quantity],
          status: complete ? :expanded : :unresolved, pacing: pacing,
          steps: @steps, external: external, external_value: external_value, surplus: quantities(@stock),
          gates: @gate_groups.values, diagnostics: @diagnostics,
          production_seconds: seconds, total_batches: complete ? @steps.sum { |step| step[:batches] } : nil})
      end

      private

      def quantities(values)
        values.select { |_, count| count.positive? }.sort_by { |id, _| id.map(&:to_s) }.map { |id, count| {id: id, quantity: count} }
      end

      def fail!(kind, **details)
        @diagnostics << {kind: kind, **details}
        raise Unresolved
      end

      def bounded(value, id)
        fail!(:quantity_limit, id: id) unless value.is_a?(Integer) && value >= 0 && value <= MAX_QUANTITY
        value
      end

      def edge_quantity(edge)
        value = edge[:attributes][@spec[:quantity_attribute]]
        unless value.is_a?(Integer) && value.positive? && value <= MAX_QUANTITY
          fail!(:invalid_quantity, address: edge[:address], attribute: @spec[:quantity_attribute])
        end
        value
      end

      def demand(id, quantity, path)
        @visits += 1
        fail!(:expansion_limit, id: id) if @visits > MAX_STEPS || path.size >= MAX_DEPTH
        bounded(quantity, id)
        fail!(:missing_resource, id: id) unless @graph.nodes.include?(id) && !@graph.processes.include?(id)
        used = [@stock[id], quantity].min
        @stock[id] -= used
        quantity -= used
        return if quantity.zero?
        fail!(:cycle, id: id, path: path + [id]) if path.include?(id)

        candidates = @graph.incoming(id).select { |edge| edge[:role] == :produces }.map { |edge| edge[:source] }.uniq.sort_by { |key| key.map(&:to_s) }
        process = @recipes[id]
        if @spec[:external].include?(id) || (candidates.empty? && !process)
          @external[id] = bounded(@external[id] + quantity, id)
          return
        end
        if process
          fail!(:invalid_recipe, id: id, process: process, candidates: candidates) unless candidates.include?(process)
        elsif candidates.size == 1
          process = candidates.first
        else
          fail!(:ambiguous_recipe, id: id, candidates: candidates)
        end

        outgoing = @graph.outgoing(process).select { |edge| edge[:role] == :produces }
        outputs = Hash.new(0)
        outgoing.each { |edge| outputs[edge[:target]] = bounded(outputs[edge[:target]] + edge_quantity(edge), edge[:target]) }
        per_batch = outputs.fetch(id)
        batches = (quantity + per_batch - 1) / per_batch

        @graph.groups.fetch(process).each do |group|
          if CONSUMED.include?(group[:role]) && group[:match] == :any && group[:targets].size != 1
            fail!(:alternative_inputs, process: process, field: group[:field], candidates: group[:targets])
          end
          next unless GATES.include?(group[:role])
          targets = group[:targets]
          reachable = group[:match] == :any ? targets.any? { |target| @reachable[target] } : targets.all? { |target| @reachable[target] }
          @gate_groups[[process, group[:field]]] = {process: process, field: group[:field], role: group[:role],
            match: group[:match], targets: targets, reachable: reachable}
        end

        inputs = Hash.new(0)
        @graph.incoming(process).each do |edge|
          next unless CONSUMED.include?(edge[:role])
          source = edge[:source]
          inputs[source] = bounded(inputs[source] + edge_quantity(edge) * batches, source)
        end
        inputs.sort_by { |source, _| source.map(&:to_s) }.each do |source, amount|
          demand(source, amount, path + [id])
        end

        produced = outputs.to_h { |target, amount| [target, bounded(amount * batches, target)] }
        produced.each { |target, amount| @stock[target] = bounded(@stock[target] + amount, target) }
        # A prerequisite can produce this target as a byproduct; retain it
        # rather than double-consuming the requested amount.
        @stock[id] -= quantity
        duration = @graph.workspace.records.fetch(process)[@spec[:duration_field]]
        seconds = if duration.is_a?(Numeric) && duration.real? && duration.finite? && duration.positive?
          QueryExpression.bounded(duration * batches)
        end
        @steps << {process: process, batches: batches, inputs: quantities(inputs), outputs: quantities(produced), seconds: seconds}
      end
    end
  end
end
