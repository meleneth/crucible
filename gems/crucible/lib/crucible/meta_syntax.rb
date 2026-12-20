# frozen_string_literal: true
require "prism"
require "digest"

module Crucible
  # Shared restricted literal and declaration syntax. Semantic compilation
  # and source editing use the identical parser boundary.
  module MetaSyntax
    private

    def parse_meta_syntax(source)
      unless source.is_a?(String) && source.valid_encoding? && source.bytesize <= MetaSource::MAX_BYTES
        raise Invalid, "Expected valid meta-DSL under 64 KiB"
      end
      @source = source.dup.freeze
      @revision = Digest::SHA256.hexdigest(@source).freeze
      parsed = Prism.parse(@source)
      raise Invalid, parsed.errors.map(&:message).join("; ") unless parsed.success?
      statements(parsed.value.statements)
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

    def arguments(node)
      args = node.arguments&.arguments || []
      kwargs = args.last.is_a?(Prism::KeywordHashNode) ? literal(args.last) : {}
      args = args[0...-1] if args.last.is_a?(Prism::KeywordHashNode)
      [args.map { |arg| literal(arg) }, kwargs]
    end

    def literal(node, depth = 0)
      fail_at(node, "Literal nesting exceeds #{MetaSource::MAX_DEPTH}") if depth > MetaSource::MAX_DEPTH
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
