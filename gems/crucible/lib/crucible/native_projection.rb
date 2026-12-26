# frozen_string_literal: true

module Crucible
  # A deliberately partial, source-preserving projection of existing Ruby DSLs.
  # Only immediate calls in configured lexical scopes are observed. No loops,
  # lambdas, requires, interpolation, or user code are ever evaluated.
  class NativeProjection
    SCALARS = [Prism::SymbolNode, Prism::StringNode, Prism::IntegerNode,
               Prism::FloatNode, Prism::TrueNode, Prism::FalseNode].freeze

    attr_reader :records, :ranges, :report

    def initialize(domain, grammar, root, source, literal:)
      @records = {}
      @ranges = {}
      @opaque = []
      @literal = literal
      @source = source
      grammar.native_records.each do |type, spec|
        properties = domain.definition(type)[:properties]
        candidates(root, spec).each_with_index do |(call, parent), index|
          id = identity(call, parent, spec, index)
          next unless id
          key = [type, id]
          raise Invalid, "Duplicate native record #{key.inspect}" if @records.key?(key)
          @records[key] = read_fields(call, spec, properties, key)
        end
      end
      @report = Crucible.freeze_tree({partial: true, records: @records.size,
        editable_literals: @ranges.size, opaque_fields: @opaque})
    end

    private

    def statements(block)
      block.is_a?(Prism::BlockNode) && block.parameters.nil? &&
        block.body.is_a?(Prism::StatementsNode) ? block.body.body : []
    end

    def receiver_text(call)
      receiver = call.receiver
      return nil unless receiver
      @source.byteslice(receiver.location.start_offset...receiver.location.end_offset)
    end

    def candidates(root, spec)
      scopes = if spec[:within]
        root.filter_map do |node|
          next unless node.is_a?(Prism::CallNode) && node.name == spec[:within] &&
            receiver_text(node) == spec[:receiver]
          [statements(node.block), node]
        end
      else
        [[root, nil]]
      end
      scopes.flat_map do |nodes, parent|
        nodes.filter_map do |node|
          [node, parent] if node.is_a?(Prism::CallNode) && node.receiver.nil? && node.name == spec[:token]
        end
      end
    end

    def identity(call, parent, spec, index)
      node = case spec[:identity]
      when :argument then call.arguments&.arguments&.first
      when :parent then parent&.arguments&.arguments&.first
      when :ordinal then return :"#{spec[:token]}_#{index + 1}"
      when :singleton then return spec[:token]
      end
      node.is_a?(Prism::SymbolNode) ? @literal.call(node) : nil
    end

    def read_fields(call, spec, properties, key)
      nodes = spec[:form] == :block ? block_fields(call, properties) : keyword_fields(call, properties)
      nodes.each_with_object({}) do |(name, node), fields|
        if scalar_literal?(node)
          fields[name] = @literal.call(node)
          @ranges[[key, name]] = [node.location.start_offset, node.location.end_offset]
        else
          @opaque << {id: key, field: name, line: node.location.start_line}
        end
      end
    end

    def scalar_literal?(node)
      return false unless SCALARS.any? { |kind| node.is_a?(kind) }
      # Heredoc locations can address only their opener. Replacing an opener
      # would orphan its body, so these remain opaque until trivia-aware editing.
      if node.is_a?(Prism::StringNode)
        text = @source.byteslice(node.location.start_offset...node.location.end_offset)
        return false if text.start_with?("<<")
      end
      true
    end

    def block_fields(call, properties)
      statements(call.block).each_with_object({}) do |node, fields|
        next unless node.is_a?(Prism::CallNode) && node.receiver.nil? && properties.key?(node.name)
        raise Invalid, "Duplicate native field #{node.name}" if fields.key?(node.name)
        args = node.arguments&.arguments || []
        fields[node.name] = args.size == 1 && node.block.nil? ? args.first : node
      end
    end

    def keyword_fields(call, properties)
      kwargs = call.arguments&.arguments&.last
      return {} unless kwargs.is_a?(Prism::KeywordHashNode)
      # A splat or computed key can override any named literal. Do not
      # present such a call as a reliable editable record.
      unless kwargs.elements.all? { |element| element.is_a?(Prism::AssocNode) && element.key.is_a?(Prism::SymbolNode) }
        return properties.keys.to_h { |name| [name, kwargs] }
      end
      kwargs.elements.each_with_object({}) do |entry, fields|
        name = @literal.call(entry.key)
        next unless properties.key?(name)
        raise Invalid, "Duplicate native field #{name}" if fields.key?(name)
        fields[name] = entry.value
      end
    end
  end
end
