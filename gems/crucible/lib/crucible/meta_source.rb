# frozen_string_literal: true
require "prism"
require "digest"

module Crucible
  # Compile authored Ruby-shaped declarations into the existing trusted builders.
  # Only a closed set of receiverless calls, literal arguments and blocks is
  # interpreted. Neither Ruby eval nor arbitrary method dispatch is involved.
  class MetaSource
    MAX_BYTES = 64 * 1024
    MAX_DEPTH = 32
    ROOT = %i[vocabulary domain grammar affordances workbench].freeze
    RULES = Crucible.freeze_tree({
      vocabulary: {semantic: :concept},
      concept: {references: nil, role: nil, collection: nil, optional: nil,
                alternatives: nil, kind: nil, attribute: nil},
      domain: {semantic_type: nil, definition: :definition, dependency_view: nil, projection: :projection},
      definition: {property: nil, relationship: nil, uses: nil, consumes: nil,
                   produces: nil, requires: nil, capability: nil, cost: nil,
                   unlocks: nil, operation: nil},
      projection: {processes: nil, focus: nil, roles: nil, peers: :peers},
      peers: {same: nil},
      grammar: {declaration: :declaration},
      declaration: {field: nil, entry: :entry},
      entry: {target: nil, attribute: nil},
      affordances: {register: nil},
      workbench: {view: :view},
      view: WorkbenchViewBuilder::PANEL_KINDS.to_h { |kind| [kind, nil] }.merge(synchronize_selection: nil)
    })
    attr_reader :source, :revision, :vocabulary, :domain, :grammar, :workbench

    def initialize(source)
      unless source.is_a?(String) && source.valid_encoding? && source.bytesize <= MAX_BYTES
        raise Invalid, "Expected valid meta-DSL under 64 KiB"
      end
      @source = source.dup.freeze
      @revision = Digest::SHA256.hexdigest(@source).freeze
      parsed = Prism.parse(@source)
      raise Invalid, parsed.errors.map(&:message).join("; ") unless parsed.success?
      sections = {}
      statements(parsed.value.statements).each do |node|
        check_call!(node, ROOT)
        fail_at(node, "Duplicate section #{node.name}") if sections.key?(node.name)
        args, kwargs = arguments(node)
        expected = %i[domain workbench].include?(node.name) ? 1 : 0
        unless kwargs.empty? && args.size == expected && args.all? { |arg| arg.is_a?(Symbol) }
          fail_at(node, "Invalid section arguments")
        end
        sections[node.name] = [args, body(node, required: true)]
      end
      %i[domain workbench].each { |name| raise Invalid, "Missing #{name} section" unless sections.key?(name) }
      @vocabulary = Crucible.vocabulary(&section_block(sections, :vocabulary))
      @domain = Crucible.domain(*sections.fetch(:domain).first, vocabulary: @vocabulary, &section_block(sections, :domain))
      @grammar = Crucible.grammar(@domain, &section_block(sections, :grammar))
      registry = Affordances.new
      apply(registry, sections.fetch(:affordances, [[], []]).last, :affordances)
      @workbench = Crucible.workbench(*sections.fetch(:workbench).first, domain: @domain,
        affordances: registry, &section_block(sections, :workbench))
      freeze
    rescue Invalid
      raise
    rescue ArgumentError, TypeError, NoMethodError, KeyError => error
      raise Invalid, "Invalid meta-DSL contract: #{error.message}"
    end

    def schema
      Crucible.freeze_tree({domain: domain.schema, grammar: grammar.declarations, workbench: workbench.schema})
    end

    private

    def section_block(sections, name)
      compiler = self
      nodes = sections.fetch(name, [[], []]).last
      proc { compiler.__send__(:apply, self, nodes, name) }
    end

    def statements(node)
      return [] unless node
      fail_at(node, "Expected declaration statements") unless node.is_a?(Prism::StatementsNode)
      node.body
    end

    def body(node, required:)
      block = node.block
      if required
        unless block.is_a?(Prism::BlockNode) && block.parameters.nil?
          fail_at(node, "Expected a block without parameters")
        end
        statements(block.body)
      else
        fail_at(node, "Unexpected block") if block
        []
      end
    end

    def check_call!(node, allowed)
      unless node.is_a?(Prism::CallNode) && node.receiver.nil? && allowed.include?(node.name)
        fail_at(node, "Unsupported declaration or expression")
      end
    end

    def apply(builder, nodes, context, depth = 0)
      raise Invalid, "Meta-DSL nesting exceeds #{MAX_DEPTH}" if depth > MAX_DEPTH
      rules = RULES.fetch(context)
      nodes.each do |node|
        check_call!(node, rules.keys)
        child = rules.fetch(node.name)
        args, kwargs = arguments(node)
        children = body(node, required: !child.nil?)
        compiler = self
        block = child ? proc { compiler.__send__(:apply, self, children, child, depth + 1) } : nil
        begin
          builder.public_send(node.name, *args, **kwargs, &block)
        rescue Invalid, ArgumentError, TypeError, NoMethodError, KeyError => error
          fail_at(node, error.message)
        end
      end
    end

    def arguments(node)
      args = node.arguments&.arguments || []
      kwargs = args.last.is_a?(Prism::KeywordHashNode) ? literal(args.last) : {}
      args = args[0...-1] if args.last.is_a?(Prism::KeywordHashNode)
      [args.map { |arg| literal(arg) }, kwargs]
    end

    def literal(node, depth = 0)
      fail_at(node, "Literal nesting exceeds #{MAX_DEPTH}") if depth > MAX_DEPTH
      case node
      when Prism::SymbolNode then node.unescaped.to_sym
      when Prism::StringNode then node.unescaped
      when Prism::IntegerNode then node.value
      when Prism::FloatNode
        fail_at(node, "Expected finite number") unless node.value.finite?
        node.value
      when Prism::TrueNode then true
      when Prism::FalseNode then false
      when Prism::NilNode then nil
      when Prism::ArrayNode then node.elements.map { |element| literal(element, depth + 1) }
      when Prism::HashNode, Prism::KeywordHashNode
        node.elements.each_with_object({}) do |entry, hash|
          fail_at(entry, "Expected literal key/value pair") unless entry.is_a?(Prism::AssocNode)
          key = literal(entry.key, depth + 1)
          fail_at(entry, "Expected unique symbol key") unless key.is_a?(Symbol) && !hash.key?(key)
          hash[key] = literal(entry.value, depth + 1)
        end
      else fail_at(node, "Unsupported literal expression")
      end
    end

    def fail_at(node, message)
      raise Invalid, "Meta-DSL line #{node.location.start_line}: #{message}"
    end
  end
end
