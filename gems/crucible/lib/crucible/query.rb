# frozen_string_literal: true

module Crucible
  # A bounded relational query over a single immutable workspace revision and
  # the current view's existing dependency report. No authored Ruby executes.
  module Query
    MAX_QUERIES = 32
    MAX_TERMS = 16
    OPERATORS = %i[eq ne lt lte gt gte contains present missing].freeze
    AUDITS = %i[reachable unreachable missing_producers unused_products unconnected blocked_processes blocked_cycles].freeze
    METRICS = {
      incoming: :integer, outgoing: :integer, upstream: :integer, downstream: :integer,
      unconnected_peers: :integer, progression_state: :symbol,
      blocked_requirements: :integer, producer_count: :integer
    }.freeze

    def self.identifier!(name)
      unless name.is_a?(Symbol) && /\A[a-z_][a-zA-Z0-9_]{0,63}\z/.match?(name.to_s)
        raise Invalid, "Invalid query identity"
      end
      name
    end

    def self.compile(definitions, domain)
      raise Invalid, "Too many view queries" if definitions.size > MAX_QUERIES
      compiled = {}
      active = {}
      resolve = lambda do |name|
        return compiled[name] if compiled.key?(name)
        raise Invalid, "Cyclic query #{name}" if active[name]
        raw = definitions.fetch(name) { raise Invalid, "Unknown query #{name}" }
        active[name] = true
        type = raw[:from] || resolve.call(raw[:based_on])[:definition]
        properties = domain.definition(type)[:properties]
        field_type = lambda do |kind, field|
          if kind == :metric
            METRICS.fetch(field) { raise Invalid, "Unknown query metric #{field}" }
          else
            descriptor = properties.fetch(field) { raise Invalid, "Unknown query property #{field} on #{type}" }
            domain.resolve_type(descriptor.fetch(:type)).fetch(:base)
          end
        end
        raw[:predicates].each do |term|
          base = field_type.call(term[:kind], term[:field])
          op, value = term.values_at(:operator, :value)
          raise Invalid, "Unknown query operator #{op}" unless OPERATORS.include?(op)
          if %i[present missing].include?(op)
            raise Invalid, "Presence predicate takes no value" unless value.nil?
          else
            raise Invalid, "Invalid query operand for #{term[:field]}" unless domain.check_value(value, {type: base})
          end
          if %i[lt lte gt gte].include?(op) && !%i[integer decimal string symbol].include?(base)
            raise Invalid, "Unordered query operand #{term[:field]}"
          end
          raise Invalid, "Contains requires a string property" if op == :contains && base != :string
        end
        raw[:audits].each { |flag| raise Invalid, "Unknown audit predicate #{flag}" unless AUDITS.include?(flag) }
        columns = raw[:columns].map do |column|
          base = field_type.call(column[:kind], column[:field])
          label = column[:label] || column[:field].to_s.tr("_", " ")
          raise Invalid, "Invalid query column label" unless label.is_a?(String) && !label.strip.empty?
          column.merge(type: base, label: label)
        end
        keys = columns.map { |column| column.values_at(:kind, :field) }
        raise Invalid, "Duplicate query columns" unless keys.uniq == keys
        raw[:orders].each do |order|
          base = field_type.call(order[:kind], order[:field])
          unless %i[asc desc].include?(order[:direction]) && %i[integer decimal string symbol].include?(base)
            raise Invalid, "Invalid query ordering"
          end
        end
        group = raw[:group_by]
        group_type = field_type.call(:property, group) if group
        compiled[name] = raw.merge(definition: type, columns: columns, group_type: group_type)
        active.delete(name)
        compiled[name]
      end
      definitions.each_key { |name| resolve.call(name) }
      Crucible.freeze_tree(definitions.keys.to_h { |name| [name, compiled.fetch(name)] })
    end

    def self.evaluate(queries, graph, report)
      return {}.freeze if queries.empty?
      records = graph.workspace.records
      audit = report.fetch(:audit)
      progression = audit.fetch(:progression).to_h { |entry| [entry[:id], entry] }
      nodes = graph.nodes.to_h { |id| [id, true] }
      audit_sets = AUDITS.to_h do |flag|
        ids = audit.fetch(flag)
        ids = ids.map { |entry| entry.fetch(:id) } if flag == :blocked_processes
        ids = ids.flatten(1) if flag == :blocked_cycles
        [flag, ids.to_h { |id| [id, true] }]
      end
      cache = {}
      value_for = lambda do |id, kind, field|
        return records.fetch(id)[field] if kind == :property
        return nil unless nodes[id]
        cache.fetch([id, field]) do
          entry = progression[id]
          cache[[id, field]] = case field
          when :incoming then graph.incoming(id).size
          when :outgoing then graph.outgoing(id).size
          when :upstream then graph.upstream(id).size
          when :downstream then graph.downstream(id).size
          when :unconnected_peers then graph.unconnected_peers(id).size
          when :progression_state then entry&.fetch(:state)
          when :blocked_requirements then entry[:requirements].count { |group| !group[:satisfied] } if entry && entry[:kind] == :process
          when :producer_count then entry[:producers].size if entry && entry[:kind] == :entity
          end
        end
      end
      results = {}
      run = lambda do |name|
        return results[name] if results.key?(name)
        spec = queries.fetch(name)
        ids = if spec[:based_on]
          run.call(spec[:based_on])[:rows].map { |row| row[:id] }
        else
          records.keys.select { |id| id.first == spec[:definition] }
        end
        ids = ids.select do |id|
          spec[:audits].all? { |flag| audit_sets.fetch(flag).key?(id) } &&
            spec[:predicates].all? { |term| compare(value_for.call(id, term[:kind], term[:field]), term[:operator], term[:value]) }
        end
        ids = ids.sort do |a, b|
          result = 0
          spec[:orders].each do |order|
            x, y = [a, b].map { |id| value_for.call(id, order[:kind], order[:field]) }
            # Missing values remain last in either direction.
            result = if x.nil? || y.nil?
              (x.nil? ? 1 : 0) <=> (y.nil? ? 1 : 0)
            else
              comparison = x <=> y
              order[:direction] == :desc ? -comparison : comparison
            end
            break unless result.zero?
          end
          result.zero? ? (a.map(&:to_s) <=> b.map(&:to_s)) : result
        end
        rows = ids.map do |id|
          {id: id, values: spec[:columns].map { |column| value_for.call(id, column[:kind], column[:field]) }}
        end
        result = {definition: spec[:definition], columns: spec[:columns], rows: rows, count: rows.size}
        if spec[:group_by]
          groups = ids.group_by { |id| records.fetch(id)[spec[:group_by]] }
          result[:group_by] = spec[:group_by]
          result[:groups] = groups.map { |value, members| {value: value, count: members.size} }
            .sort_by { |group| [-group[:count], group[:value].nil? ? 1 : 0, group[:value].to_s] }
        end
        results[name] = result
      end
      queries.each_key { |name| run.call(name) }
      Crucible.freeze_tree(queries.keys.to_h { |name| [name, results.fetch(name)] })
    end

    def self.compare(actual, operator, expected)
      return !actual.nil? if operator == :present
      return actual.nil? if operator == :missing
      return false if actual.nil?
      case operator
      when :eq then actual == expected
      when :ne then actual != expected
      when :lt then (actual <=> expected) < 0
      when :lte then (actual <=> expected) <= 0
      when :gt then (actual <=> expected) > 0
      when :gte then (actual <=> expected) >= 0
      when :contains then actual.include?(expected)
      end
    end

    class Builder
      def initialize(from:, based_on:)
        unless (from.nil? ^ based_on.nil?)
          raise Invalid, "Query needs exactly one from or based_on"
        end
        Query.identifier!(from.nil? ? based_on : from)
        @spec = {from: from, based_on: based_on, predicates: [], audits: [], columns: [], orders: []}
      end

      def where(field, operator, value = nil) = term(:predicates, kind: :property, field: field, operator: operator, value: value)
      def where_metric(field, operator, value = nil) = term(:predicates, kind: :metric, field: field, operator: operator, value: value)
      def audit(flag)
        Query.identifier!(flag)
        raise Invalid, "Too many audit predicates" if @spec[:audits].size >= MAX_TERMS
        @spec[:audits] << flag
      end
      def column(field, label: nil) = term(:columns, kind: :property, field: field, label: label)
      def metric(field, label: nil) = term(:columns, kind: :metric, field: field, label: label)
      def order_by(field, direction: :asc, metric: false)
        raise Invalid, "Expected boolean metric flag" unless metric == true || metric == false
        term(:orders, kind: metric ? :metric : :property, field: field, direction: direction)
      end
      def group_by(field)
        Query.identifier!(field)
        raise Invalid, "Duplicate query grouping" if @spec.key?(:group_by)
        @spec[:group_by] = field
      end
      def compile = Crucible.freeze_tree(@spec)

      private

      def term(list, **fields)
        Query.identifier!(fields.fetch(:field))
        raise Invalid, "Too many query terms" if @spec[list].size >= MAX_TERMS
        @spec[list] << fields
      end
    end
  end
end
