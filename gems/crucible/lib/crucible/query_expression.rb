# frozen_string_literal: true

module Crucible
  # A small, typed expression algebra. Compiled nodes contain only data and
  # resolved relationship/type information; no callable comes from source.
  module QueryExpression
    MAX_DEPTH = 12
    MAX_NODES = 128
    MAX_STEPS = 1_000_000
    MAX_MAGNITUDE = (2**53) - 1
    NUMERIC = %i[integer decimal].freeze
    ARITHMETIC = %i[add subtract multiply divide].freeze
    REDUCERS = %i[sum product mean minimum maximum count count_present].freeze

    def self.merge_type(a, b)
      return b if a == :nil
      return a if b == :nil || a == b
      return :decimal if NUMERIC.include?(a) && NUMERIC.include?(b)
      raise Invalid, "Incompatible expression types #{a.inspect} and #{b.inspect}"
    end

    def self.scalar?(type) = %i[integer decimal string symbol boolean].include?(type)

    def self.reducer_type(operator, member)
      raise Invalid, "Unknown aggregate #{operator}" unless REDUCERS.include?(operator)
      return :integer if %i[count count_present].include?(operator) && scalar?(member)
      raise Invalid, "Numeric aggregate requires numeric values" unless NUMERIC.include?(member)
      operator == :mean ? :decimal : member
    end

    # Strict numeric reductions: a missing member makes a numeric aggregate
    # unknown. Empty sums/products have the algebraic identities 0/1.
    def self.reduce(operator, values)
      return values.size if operator == :count
      return values.count { |value| !value.nil? } if operator == :count_present
      return nil if values.any?(&:nil?)
      result = case operator
      when :sum then values.sum
      when :product
        values.reduce(1) do |product, value|
          next_product = bounded(product * value)
          break nil if next_product.nil?
          next_product
        end
      when :mean then values.empty? ? nil : values.sum.fdiv(values.size)
      when :minimum then values.min
      when :maximum then values.max
      end
      bounded(result)
    end

    def self.bounded(value)
      return value unless value.is_a?(Numeric)
      value if value.real? && value.finite? && value.abs <= MAX_MAGNITUDE
    end

    class Compiler
      def initialize(domain, parameters: {}, &calculation_type)
        @domain = domain
        @parameters = parameters
        @calculation_type = calculation_type
        @nodes = 0
      end

      def compile(expression, definition, edge: nil, root: true, depth: 0)
        @nodes += 1
        raise Invalid, "Expression exceeds complexity limit" if @nodes > MAX_NODES || depth > MAX_DEPTH
        unless expression.is_a?(Array)
          type = case expression
          when Integer then :integer
          when Float then :decimal
          when String then :string
          when Symbol then :symbol
          when TrueClass, FalseClass then :boolean
          when NilClass then :nil
          else raise Invalid, "Invalid expression literal"
          end
          if expression.is_a?(Numeric) && QueryExpression.bounded(expression).nil?
            raise Invalid, "Expression numeric literal exceeds range"
          end
          return {op: :literal, type: type, value: expression}
        end
        op, *args = expression
        child = ->(arg) { compile(arg, definition, edge: edge, root: root, depth: depth + 1) }
        case op
        when :field, :edge, :metric, :calc, :param
          arity!(op, args, 1)
          field = Query.identifier!(args.first)
          type = case op
          when :field
            descriptor_type(@domain.definition(definition)[:properties], field)
          when :edge
            raise Invalid, "Edge reference requires relationship traversal" unless edge
            descriptor_type(edge[:attributes], field)
          when :metric
            Query::METRICS.fetch(field) { raise Invalid, "Unknown expression metric #{field}" }
          when :param
            @parameters.fetch(field) { raise Invalid, "Unknown parameter #{field}" }.fetch(:base)
          when :calc
            raise Invalid, "Calculation references must be at the query record scope" unless root
            @calculation_type.call(field)
          end
          {op: op, type: type, field: field}
        when :catalog
          arity!(op, args, 2)
          field, member = args.map { |value| Query.identifier!(value) }
          descriptor = @domain.definition(definition)[:properties].fetch(field) { raise Invalid, "Unknown classification #{field}" }
          catalog = descriptor[:catalog] || raise(Invalid, "Expected classification #{field}")
          type = descriptor_type(@domain.definition(catalog)[:properties], member)
          {op: op, type: type, field: field, catalog: catalog, member: member}
        when :related
          arity!(op, args, 2)
          relationship = Query.identifier!(args.first)
          descriptor = @domain.definition(definition)[:relationships].fetch(relationship) do
            raise Invalid, "Unknown expression relationship #{relationship} on #{definition}"
          end
          branches = Array(descriptor[:target]).to_h do |target|
            [target, compile(args.last, target, edge: descriptor, root: false, depth: depth + 1)]
          end
          type = branches.values.map { |branch| branch[:type] }.reduce { |a, b| QueryExpression.merge_type(a, b) }
          raise Invalid, "Relationship expression must return a scalar" unless QueryExpression.scalar?(type)
          {op: op, type: [:list, type], field: relationship, branches: branches}
        when *ARITHMETIC
          arity!(op, args, 2)
          operands = args.map(&child)
          types = operands.map { |operand| operand[:type] }
          raise Invalid, "Arithmetic requires numeric scalars" unless types.all? { |type| NUMERIC.include?(type) }
          type = op == :divide ? :decimal : QueryExpression.merge_type(*types)
          {op: op, type: type, operands: operands}
        when *REDUCERS
          arity!(op, args, 1)
          operand = child.call(args.first)
          unless operand[:type].is_a?(Array) && operand[:type].first == :list
            raise Invalid, "Reducer requires a relationship collection"
          end
          {op: op, type: QueryExpression.reducer_type(op, operand[:type].last), operands: [operand]}
        when :coalesce
          arity!(op, args, 2)
          operands = args.map(&child)
          type = QueryExpression.merge_type(*operands.map { |operand| operand[:type] })
          raise Invalid, "Coalesce requires scalar operands" unless QueryExpression.scalar?(type)
          {op: op, type: type, operands: operands}
        else
          raise Invalid, "Unknown expression operator #{op.inspect}"
        end
      end

      private

      def arity!(op, args, count)
        raise Invalid, "Expression #{op} requires #{count} arguments" unless args.size == count
      end

      def descriptor_type(descriptors, field)
        descriptor = descriptors.fetch(field) { raise Invalid, "Unknown expression field #{field}" }
        @domain.resolve_type(descriptor[:type]).fetch(:base)
      end
    end

    class Evaluator
      def initialize(workspace, parameters: {}, &metric)
        @workspace = workspace
        @parameters = parameters
        @metric = metric
        @steps = 0
      end

      def evaluate(node, id, edge = nil, &calculation)
        step!
        result = case node[:op]
        when :literal then node[:value]
        when :param then @parameters.fetch(node[:field])
        when :field then @workspace.records.fetch(id)[node[:field]]
        when :edge then edge.fetch(:attributes)[node[:field]]
        when :catalog
          reference = @workspace.records.fetch(id)[node[:field]]
          @workspace.records.fetch([node[:catalog], reference])[node[:member]] unless reference.nil?
        when :metric then @metric.call(id, node[:field])
        when :calc then calculation.call(node[:field])
        when :related
          descriptor = @workspace.domain.definition(id.first)[:relationships].fetch(node[:field])
          @workspace.entries_for(@workspace.records.fetch(id)[node[:field]], descriptor).map do |entry|
            target = entry.fetch(:target)
            evaluate(node[:branches].fetch(target.first), target, entry, &calculation)
          end
        when :coalesce
          first = evaluate(node[:operands].first, id, edge, &calculation)
          first.nil? ? evaluate(node[:operands].last, id, edge, &calculation) : first
        when *ARITHMETIC
          a, b = node[:operands].map { |operand| evaluate(operand, id, edge, &calculation) }
          if !a.nil? && !b.nil?
            case node[:op]
            when :add then a + b
            when :subtract then a - b
            when :multiply then a * b
            when :divide then a.fdiv(b) unless b.zero?
            end
          end
        when *REDUCERS
          values = evaluate(node[:operands].first, id, edge, &calculation)
          QueryExpression.reduce(node[:op], values)
        end
        QueryExpression.bounded(result)
      end

      private

      def step!
        @steps += 1
        raise Invalid, "Query expression evaluation budget exceeded" if @steps > MAX_STEPS
      end
    end
  end
end
