# frozen_string_literal: true

require_relative "native_formula"
require_relative "native_tree"
require_relative "native_affordances"

module Crucible
  # A deliberately partial, source-preserving projection of existing Ruby DSLs.
  # Only immediate calls in configured lexical scopes are observed. No loops,
  # lambdas, requires, interpolation, or user code are ever evaluated.
  class NativeProjection
    SCALARS = [Prism::SymbolNode, Prism::StringNode, Prism::IntegerNode,
               Prism::FloatNode, Prism::TrueNode, Prism::FalseNode].freeze

    attr_reader :records, :ranges, :report, :slots

    def initialize(domain, grammar, root, source, literal:)
      @records = {}
      @ranges = {}
      @opaque = []
      @fields = []
      @slots = {}
      @literal = literal
      @source = source
      @domain = domain
      grammar.native_records.each do |type, spec|
        properties = domain.definition(type)[:properties]
        bindings = grammar.native_fields.select { |(owner, _), _| owner == type }.to_h { |(_, field), binding| [field, binding] }
        candidates(root, spec).each_with_index do |(call, parent), index|
          id = identity(call, parent, spec, index)
          next unless id
          key = [type, id]
          raise Invalid, "Duplicate native record #{key.inspect}" if @records.key?(key)
          @records[key] = read_fields(call, spec, properties, key, bindings)
        end
      end
      @report = Crucible.freeze_tree({partial: true, records: @records.size,
        editable_literals: @ranges.size, opaque_fields: @opaque, fields: @fields,
        analyses: NativeAffordances.analyses(grammar.native_analyses, @records)})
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
      scopes = [[root, nil]]
      Array(spec[:within]).each_with_index do |token, depth|
        receiver = depth.zero? ? spec[:receiver] : nil
        scopes = scopes.flat_map do |nodes, _|
          nodes.filter_map do |node|
            next unless node.is_a?(Prism::CallNode) && node.name == token && receiver_text(node) == receiver
            [statements(node.block), node]
          end
        end
      end
      scopes.flat_map do |nodes, parent|
        nodes.filter_map do |node|
          [node, parent] if node.is_a?(Prism::CallNode) && receiver_text(node) == spec[:record_receiver] && node.name == spec[:token]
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

    def read_fields(call, spec, properties, key, bindings)
      declared = properties.merge(bindings)
      nodes = spec[:form] == :block ? block_fields(call, declared, bindings) : keyword_fields(call, declared, spec)
      nodes.each_with_object({}) do |(name, node), fields|
        binding = bindings[name]
        supported = binding && project_field(key, name, node, binding, properties[name])
        if properties.key?(name)
          if scalar_literal?(node)
            fields[name] = @literal.call(node)
            @ranges[[key, name]] = [node.location.start_offset, node.location.end_offset]
          elsif !supported
            @opaque << {id: key, field: name, line: node.location.start_line}
          end
        end
      end
    end

    def project_field(key, name, node, binding, descriptor)
      view = binding[:view]
      if view == :formula
        begin
          points = NativeFormula.project(node, binding[:samples])
          return false if descriptor && points.any? { |point| !@domain.check_value(point[:value], descriptor) }
          range = [node.location.start_offset, node.location.end_offset]
          @slots[[key, name, []]] = {kind: :formula, range: range, samples: binding[:samples]}
          @fields << {id: key, field: name, view: view, source: @source.byteslice(range[0]...range[1]), points: points}
          return true
        rescue Invalid
          return false
        end
      end
      tree = NativeTree.new(@source, node, repeated: binding[:repeated], calls: binding.fetch(:calls, []))
      tree.slots.each { |path, slot| @slots[[key, name, path]] = slot }
      @fields << {id: key, field: name, view: view, tree: tree.tree,
        visual: tree.complete ? NativeAffordances.field(view, tree.value) : nil}
      true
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

    def block_fields(call, properties, bindings)
      statements(call.block).each_with_object({}) do |node, fields|
        next unless node.is_a?(Prism::CallNode) && node.receiver.nil? && properties.key?(node.name)
        args = node.arguments&.arguments || []
        value = args.size == 1 && node.block.nil? ? args.first : node
        if bindings.dig(node.name, :repeated)
          (fields[node.name] ||= []) << value
        else
          raise Invalid, "Duplicate native field #{node.name}" if fields.key?(node.name)
          fields[node.name] = value
        end
      end
    end

    def keyword_fields(call, properties, spec)
      args = call.arguments&.arguments || []
      kwargs = args.last
      positional = spec.fetch(:positions, []).zip(args).to_h.reject { |_, value| value.nil? || value.is_a?(Prism::KeywordHashNode) }
      return positional unless kwargs.is_a?(Prism::KeywordHashNode)
      # A splat or computed key can override any named literal. Do not
      # present such a call as a reliable editable record.
      unless kwargs.elements.all? { |element| element.is_a?(Prism::AssocNode) && element.key.is_a?(Prism::SymbolNode) }
        return properties.keys.to_h { |name| [name, kwargs] }
      end
      kwargs.elements.each_with_object(positional) do |entry, fields|
        name = @literal.call(entry.key)
        next unless properties.key?(name)
        raise Invalid, "Duplicate native field #{name}" if fields.key?(name)
        fields[name] = entry.value
      end
    end
  end
end
