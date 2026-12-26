# frozen_string_literal: true

module Crucible
  # Small numeric expression language extracted from literal Ruby lambdas.
  # No Ruby calls, constants, assignment, closures, or arbitrary evaluation.
  module NativeFormula
    MAX_DEPTH = 24
    MAX_MAGNITUDE = 1_000_000_000
    OPERATORS = %i[+ - * / < <= > >= == !=].freeze

    def self.parse(text)
      parsed = Prism.parse(text)
      nodes = parsed.value.statements&.body || []
      unless parsed.success? && nodes.size == 1 &&
             nodes.first.location.start_offset.zero? && nodes.first.location.end_offset == text.bytesize
        raise Invalid, "Expected one complete formula expression"
      end
      nodes.first
    end

    def self.compile(node, samples)
      names = samples.first&.keys || []
      if node.is_a?(Prism::LambdaNode)
        unless node.parameters.is_a?(Prism::BlockParametersNode) && node.parameters.locals.empty?
          raise Invalid, "Formula requires explicit named parameters"
        end
        params = node.parameters.parameters
        required = params&.requireds || []
        unless params && required.all? { |arg| arg.is_a?(Prism::RequiredParameterNode) } &&
               required.map(&:name).sort == names.sort &&
               params.optionals.empty? && params.rest.nil? && params.posts.empty? &&
               params.keywords.empty? && params.keyword_rest.nil? && params.block.nil?
          raise Invalid, "Formula parameters must match the declared sample inputs"
        end
        node = single(node.body)
      end
      expression(node, names, 0)
    end

    def self.single(body)
      unless body.is_a?(Prism::StatementsNode) && body.body.size == 1
        raise Invalid, "Formula requires a single expression"
      end
      body.body.first
    end

    def self.expression(node, names, depth)
      raise Invalid, "Formula nesting limit exceeded" if depth > MAX_DEPTH
      next_depth = depth + 1
      case node
      when Prism::IntegerNode, Prism::FloatNode
        [:number, bounded(node.value)]
      when Prism::LocalVariableReadNode
        raise Invalid, "Unknown formula variable" unless names.include?(node.name)
        [:variable, node.name]
      when Prism::ParenthesesNode
        expression(single(node.body), names, next_depth)
      when Prism::IfNode
        unless node.subsequent.is_a?(Prism::ElseNode)
          raise Invalid, "Formula conditional needs an else expression"
        end
        [:conditional, expression(node.predicate, names, next_depth),
          expression(single(node.statements), names, next_depth),
          expression(single(node.subsequent.statements), names, next_depth)]
      when Prism::CallNode
        args = node.arguments&.arguments || []
        raise Invalid, "Unsupported numeric operation" unless node.receiver && node.block.nil?
        if %i[+@ -@].include?(node.name) && args.empty?
          [:unary, node.name, expression(node.receiver, names, next_depth)]
        elsif OPERATORS.include?(node.name) && args.size == 1
          [:binary, node.name, expression(node.receiver, names, next_depth), expression(args.first, names, next_depth)]
        else
          raise Invalid, "Unsupported numeric operation #{node.name}"
        end
      else
        raise Invalid, "Unsupported formula expression #{node.class}"
      end
    end

    def self.bounded(value)
      unless value.is_a?(Numeric) && value.real? && value.finite? && value.abs <= MAX_MAGNITUDE
        raise Invalid, "Formula result exceeds numeric bounds"
      end
      value
    end

    def self.evaluate(tree, values)
      kind, *args = tree
      case kind
      when :number then args.first
      when :variable then bounded(values.fetch(args.first))
      when :conditional
        predicate = evaluate(args[0], values)
        raise Invalid, "Expected boolean formula condition" unless predicate == true || predicate == false
        evaluate(predicate ? args[1] : args[2], values)
      when :unary
        value = bounded(evaluate(args[1], values))
        bounded(args[0] == :-@ ? -value : value)
      when :binary
        op, left, right = args
        a = bounded(evaluate(left, values))
        b = bounded(evaluate(right, values))
        case op
        when :+ then bounded(a + b)
        when :- then bounded(a - b)
        when :* then bounded(a * b)
        when :/
          raise Invalid, "Division by zero" if b.zero?
          bounded(a / b) # Preserve Ruby integer division, including negative values.
        when :< then a < b
        when :<= then a <= b
        when :> then a > b
        when :>= then a >= b
        when :== then a == b
        when :!= then a != b
        end
      else raise Invalid, "Invalid formula IR"
      end
    end

    def self.project(node, samples)
      compiled = compile(node, samples)
      samples.map { |inputs| {inputs: inputs, value: bounded(evaluate(compiled, inputs))} }
    end
  end
end
