# frozen_string_literal: true

require_relative "query_expression"
require_relative "sensitivity"
require_relative "classification_matrix"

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

    def self.compile(definitions, domain, parameters: {})
      raise Invalid, "Too many view queries" if definitions.size > MAX_QUERIES
      compiled = {}
      active = {}
      resolve = lambda do |name|
        return compiled[name] if compiled.key?(name)
        raise Invalid, "Cyclic query #{name}" if active[name]
        raw = definitions.fetch(name) { raise Invalid, "Unknown query #{name}" }
        active[name] = true
        parent = resolve.call(raw[:based_on]) if raw[:based_on]
        type = raw[:from] || parent.fetch(:definition)
        properties = domain.definition(type)[:properties]
        calculations = parent ? parent[:calculations].dup : {}
        pending = raw[:calculations]
        collision = pending.keys & (properties.keys + calculations.keys)
        raise Invalid, "Duplicate calculation or property #{collision.first}" unless collision.empty?
        visiting = {}
        calculate_type = lambda do |field|
          return calculations[field][:type] if calculations.key?(field)
          raise Invalid, "Cyclic calculation #{field}" if visiting[field]
          expression = pending.fetch(field) { raise Invalid, "Unknown calculation #{field}" }
          visiting[field] = true
          compiler = QueryExpression::Compiler.new(domain, parameters: parameters, &calculate_type)
          node = compiler.compile(expression, type)
          raise Invalid, "Calculation must return a scalar" unless QueryExpression.scalar?(node[:type])
          calculations[field] = node
          visiting.delete(field)
          node[:type]
        end
        pending.each_key { |field| calculate_type.call(field) }
        raise Invalid, "Too many inherited calculations" if calculations.size > MAX_TERMS
        field_type = lambda do |kind, field|
          if kind == :metric
            METRICS.fetch(field) { raise Invalid, "Unknown query metric #{field}" }
          elsif calculations.key?(field)
            calculations.fetch(field)[:type]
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
        aggregates = raw[:aggregates].map do |aggregate|
          base = field_type.call(aggregate[:kind], aggregate[:field])
          label = aggregate[:label] || aggregate[:name].to_s.tr("_", " ")
          raise Invalid, "Invalid aggregate label" unless label.is_a?(String) && !label.strip.empty?
          aggregate.merge(type: QueryExpression.reducer_type(aggregate[:operator], base), label: label)
        end
        compiled[name] = raw.merge(definition: type, columns: columns, group_type: group_type,
          calculations: calculations, aggregates: aggregates, matrix: ClassificationMatrix.compile(raw[:matrix], type, domain))
        active.delete(name)
        compiled[name]
      end
      definitions.each_key { |name| resolve.call(name) }
      Crucible.freeze_tree(definitions.keys.to_h { |name| [name, compiled.fetch(name)] })
    end

    def self.evaluate(queries, graph, report, scenarios: {baseline: {}}, sweeps: {})
      return {}.freeze if queries.empty?
      defaults = scenarios.fetch(:baseline)
      context = evaluation_context(graph, report)
      baseline = evaluate_once(queries, graph, parameters: defaults, context: context)
      compared = queries.keys.select { |name| queries.fetch(name)[:compare_scenarios] }
      swept = queries.select { |_, spec| !spec[:sweeps].empty? }
      return baseline if compared.empty? && swept.empty?

      # Collect requested query outputs for each unique parameter map and
      # retain only compact summaries, not intermediate alternative row sets.
      requests = Hash.new { |hash, parameters| hash[parameters] = [] }
      scenarios.each_value { |parameters| requests[parameters].concat(compared) } unless compared.empty?
      swept.each do |name, spec|
        spec[:sweeps].each do |sweep|
          experiment = sweeps.fetch(sweep)
          ([experiment[:anchor]] + experiment[:points]).each { |parameters| requests[parameters] << name }
        end
      end
      summaries = requests.to_h do |parameters, names|
        names = names.uniq
        results = parameters == defaults ? baseline : evaluate_once(queries, graph, parameters: parameters, names: names, context: context)
        compact = names.to_h do |name|
          result = results.fetch(name)
          [name, {count: result[:count], totals: result.fetch(:totals, [])}]
        end
        [parameters, compact]
      end

      Crucible.freeze_tree(baseline.to_h do |name, result|
        if compared.include?(name)
          result = result.merge(scenarios: scenarios.map do |scenario, parameters|
            {id: scenario, parameters: parameters, **summaries.fetch(parameters).fetch(name)}
          end)
        end
        if swept.key?(name)
          experiments = queries.fetch(name)[:sweeps].map do |id|
            Sensitivity.project(id, sweeps.fetch(id), result[:aggregates] || []) do |parameters|
              summaries.fetch(parameters).fetch(name)
            end
          end
          result = result.merge(sweeps: experiments)
        end
        [name, result]
      end)
    end

    def self.evaluation_context(graph, report)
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
      metric_for = lambda do |id, field|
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
      {audit_sets: audit_sets, metric_for: metric_for}
    end
    private_class_method :evaluation_context

    def self.evaluate_once(queries, graph, parameters:, context:, names: queries.keys)
      records = graph.workspace.records
      audit_sets = context.fetch(:audit_sets)
      metric_for = context.fetch(:metric_for)
      evaluator = QueryExpression::Evaluator.new(graph.workspace, parameters: parameters, &metric_for)
      results = {}
      run = lambda do |name|
        return results[name] if results.key?(name)
        spec = queries.fetch(name)
        calculation_cache = {}
        calculate = lambda do |id, field|
          calculation_cache.fetch([id, field]) do
            node = spec[:calculations].fetch(field)
            calculation_cache[[id, field]] = evaluator.evaluate(node, id) { |ref| calculate.call(id, ref) }
          end
        end
        value_for = lambda do |id, kind, field|
          if kind == :metric
            metric_for.call(id, field)
          elsif spec[:calculations].key?(field)
            calculate.call(id, field)
          else
            records.fetch(id)[field]
          end
        end
        aggregate_values = lambda do |members|
          spec[:aggregates].map do |aggregate|
            values = members.map { |id| QueryExpression.bounded(value_for.call(id, aggregate[:kind], aggregate[:field])) }
            QueryExpression.reduce(aggregate[:operator], values)
          end
        end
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
        unless spec[:aggregates].empty?
          result[:aggregates] = spec[:aggregates]
          result[:totals] = aggregate_values.call(ids)
        end
        if spec[:group_by]
          groups = ids.group_by { |id| value_for.call(id, :property, spec[:group_by]) }
          result[:group_by] = spec[:group_by]
          result[:groups] = groups.map do |value, members|
            group = {value: value, count: members.size}
            group[:values] = aggregate_values.call(members) unless spec[:aggregates].empty?
            group
          end
            .sort_by { |group| [-group[:count], group[:value].nil? ? 1 : 0, group[:value].to_s] }
        end
        result[:matrix] = ClassificationMatrix.project(spec[:matrix], graph.workspace, ids) if spec[:matrix]
        results[name] = result
      end
      names.each { |name| run.call(name) }
      Crucible.freeze_tree(names.to_h { |name| [name, results.fetch(name)] })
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
        @spec = {from: from, based_on: based_on, predicates: [], audits: [], columns: [], orders: [], calculations: {}, aggregates: [], sweeps: []}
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
      def calculate(name, expression)
        Query.identifier!(name)
        raise Invalid, "Duplicate calculation #{name}" if @spec[:calculations].key?(name)
        raise Invalid, "Too many calculations" if @spec[:calculations].size >= MAX_TERMS
        @spec[:calculations][name] = expression
      end
      def aggregate(name, operator, field, label: nil, metric: false)
        Query.identifier!(name)
        raise Invalid, "Duplicate aggregate #{name}" if @spec[:aggregates].any? { |term| term[:name] == name }
        raise Invalid, "Expected boolean metric flag" unless metric == true || metric == false
        term(:aggregates, name: name, operator: operator, kind: metric ? :metric : :property, field: field, label: label)
      end
      def matrix(rows, columns, row_values: nil, column_values: nil)
        raise Invalid, "Duplicate query matrix" if @spec[:matrix]
        [rows, columns].each { |field| Query.identifier!(field) }
        [row_values, column_values].compact.each do |values|
          unless values.is_a?(Array) && values.size.between?(1, ClassificationMatrix::MAX_AXIS) && values.uniq == values
            raise Invalid, "Expected bounded distinct matrix axis values"
          end
          values.each { |value| Query.identifier!(value) }
        end
        @spec[:matrix] = {rows: rows, columns: columns, row_values: row_values, column_values: column_values, rules: []}
      end

      def expect_cells(row, columns) = matrix_rules(:expected, row, columns)
      def exclude_cells(row, columns) = matrix_rules(:excluded, row, columns)

      def compare_sweep(name)
        Query.identifier!(name)
        raise Invalid, "Duplicate query sweep #{name}" if @spec[:sweeps].include?(name)
        raise Invalid, "Too many query sweeps" if @spec[:sweeps].size >= MAX_TERMS
        @spec[:sweeps] << name
      end
      def compare_scenarios
        raise Invalid, "Duplicate scenario comparison" if @spec[:compare_scenarios]
        @spec[:compare_scenarios] = true
      end
      def group_by(field)
        Query.identifier!(field)
        raise Invalid, "Duplicate query grouping" if @spec.key?(:group_by)
        @spec[:group_by] = field
      end
      def compile = Crucible.freeze_tree(@spec)

      private

      def matrix_rules(kind, row, columns)
        raise Invalid, "Declare matrix before its expectations" unless @spec[:matrix]
        Query.identifier!(row)
        unless columns.is_a?(Array) && columns.size.between?(1, ClassificationMatrix::MAX_AXIS)
          raise Invalid, "Expected bounded matrix column list"
        end
        columns.each { |column| Query.identifier!(column) }
        rules = @spec[:matrix][:rules]
        raise Invalid, "Too many matrix cells" if rules.size + columns.size > ClassificationMatrix::MAX_RULES
        columns.each { |column| rules << {row: row, column: column, kind: kind} }
      end

      def term(list, **fields)
        Query.identifier!(fields.fetch(:field))
        raise Invalid, "Too many query terms" if @spec[list].size >= MAX_TERMS
        @spec[list] << fields
      end
    end
  end
end
