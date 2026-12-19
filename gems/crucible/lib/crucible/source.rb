# frozen_string_literal: true
require "prism"
require "digest"

module Crucible
  # Canonical authoring grammar derived from a domain. Never executes source.
  # Existing arbitrary Ruby DSLs need explicit adapters.
  class Source
    attr_reader :domain, :source, :workspace, :revision

    def initialize(domain, source)
      @domain = domain
      @source = source.dup.freeze
      @revision = Digest::SHA256.hexdigest(@source).freeze
      @ranges = {}
      @declarations = {}
      parsed = Prism.parse(@source)
      raise Invalid, parsed.errors.map(&:message).join("; ") unless parsed.success?
      records = {}
      parsed.value.statements.body.each do |node|
        require_call!(node)
        type = node.name
        definition = domain.definition(type)
        args = arguments(node)
        unless args.size == 1 && node.block.is_a?(Prism::BlockNode) && node.block.parameters.nil?
          raise Invalid, "Expected definition with identity and block"
        end
        id = literal(args.first)
        raise Invalid, "Expected symbol identity" unless id.is_a?(Symbol)
        key = [type, id]
        raise Invalid, "Duplicate record #{key.inspect}" if records.key?(key)
        fields = {}
        body = node.block.body
        if body && !body.is_a?(Prism::StatementsNode)
          raise Invalid, "Unsupported definition body"
        end
        (body ? body.body : []).each do |field|
          require_call!(field)
          name = field.name
          unless definition[:properties].key?(name) || definition[:relationships].key?(name)
            raise Invalid, "Unknown field #{name}"
          end
          raise Invalid, "Duplicate field #{name}" if fields.key?(name)
          values = arguments(field)
          raise Invalid, "Expected one literal argument" unless values.size == 1 && field.block.nil?
          value = values.first
          fields[name] = literal(value)
          @ranges[[key, name]] = [value.location.start_offset, value.location.end_offset]
        end
        records[key] = fields
        @declarations[key] = [node.location.start_offset, node.location.end_offset]
      end
      @workspace = Workspace.new(domain, records)
      @ranges = Crucible.freeze_tree(@ranges)
      @declarations = Crucible.freeze_tree(@declarations)
      freeze
    end

    # Atomic multi-field source replacement. All offsets refer to this revision.
    # Only existing fields are editable in this first slice.
    def edit(changes, expected_revision: revision)
      raise Invalid, "Stale source revision" unless expected_revision == revision
      patches = changes.map do |address, value|
        first, last = @ranges.fetch(address) { raise Invalid, "Unknown or unsupported field #{address.inspect}" }
        [first, last, encode(value)]
      end
      candidate = source.b.dup
      patches.sort_by(&:first).reverse_each do |first, last, replacement|
        candidate[first...last] = replacement.b
      end
      self.class.new(domain, candidate.force_encoding(source.encoding))
    end

    def field_range(key, field)
      @ranges.fetch([key, field]) { raise Invalid, "Unknown field" }
    end

    def declaration_range(key)
      @declarations.fetch(key) { raise Invalid, "Unknown declaration" }
    end

    private

    def require_call!(node)
      unless node.is_a?(Prism::CallNode) && node.receiver.nil?
        raise Invalid, "Expected unqualified DSL call"
      end
    end

    def arguments(node)
      node.arguments ? node.arguments.arguments : []
    end

    def literal(node)
      case node
      when Prism::SymbolNode then node.unescaped.to_sym
      when Prism::StringNode then node.unescaped
      when Prism::IntegerNode, Prism::FloatNode then node.value
      when Prism::TrueNode then true
      when Prism::FalseNode then false
      when Prism::NilNode then nil
      when Prism::ArrayNode then node.elements.map { |element| literal(element) }
      when Prism::HashNode
        node.elements.each_with_object({}) do |element, result|
          raise Invalid, "Unsupported hash entry" unless element.is_a?(Prism::AssocNode)
          key = literal(element.key)
          raise Invalid, "Expected symbol key" unless key.is_a?(Symbol)
          raise Invalid, "Duplicate hash key" if result.key?(key)
          result[key] = literal(element.value)
        end
      else raise Invalid, "Unsupported expression #{node.class}"
      end
    end

    def encode(value)
      case value
      when Symbol, String, Integer, TrueClass, FalseClass, NilClass then value.inspect
      when Float
        raise Invalid, "Nonfinite literal" unless value.finite?
        value.inspect
      when Array then "[" + value.map { |entry| encode(entry) }.join(", ") + "]"
      when Hash
        raise Invalid, "Expected symbol keys" unless value.keys.all? { |key| key.is_a?(Symbol) }
        "{" + value.map { |key, entry| "#{encode(key)} => #{encode(entry)}" }.join(", ") + "}"
      else raise Invalid, "Unsupported edit value #{value.class}"
      end
    end
  end
end
