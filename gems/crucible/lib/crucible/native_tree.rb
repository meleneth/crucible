# frozen_string_literal: true

module Crucible
  # Data-only literal tree with revision-local numeric child paths. Paths do
  # not depend on user-provided hash keys, and only Prism owns byte offsets.
  class NativeTree
    MAX_DEPTH = 20
    MAX_NODES = 4096
    SCALAR_TYPES = {
      Prism::SymbolNode => :symbol, Prism::StringNode => :string,
      Prism::IntegerNode => :integer, Prism::FloatNode => :decimal,
      Prism::TrueNode => :boolean, Prism::FalseNode => :boolean
    }.freeze

    attr_reader :slots, :tree, :value, :complete

    def initialize(source, node, repeated: false, calls: [])
      @source = source
      @calls = calls
      @slots = {}
      @count = 0
      @complete = true
      if repeated
        children = node.each_with_index.map { |child, index| build(child, [index], 1) }
        @tree = {kind: :list, children: children.map(&:first), repeated: true}
        @value = children.map(&:last)
      else
        @tree, @value = build(node, [], 0)
      end
    end

    def self.parse_collection(text)
      node = NativeFormula.parse(text)
      unless node.is_a?(Prism::ArrayNode) || node.is_a?(Prism::HashNode)
        raise Invalid, "Expected a literal array or hash"
      end
      tree = new(text, node)
      raise Invalid, "Collection must contain only supported literals" unless tree.complete
      tree
    end

    private

    def snippet(node)
      @source.byteslice(node.location.start_offset...node.location.end_offset)
    end

    def range(node)
      [node.location.start_offset, node.location.end_offset]
    end

    def scalar(node)
      kind = SCALAR_TYPES[node.class]
      return unless kind
      text = snippet(node)
      return if kind == :string && text.start_with?("<<")
      value = case kind
      when :symbol then node.unescaped.to_sym
      when :string then node.unescaped
      when :integer, :decimal then node.value
      when :boolean then node.is_a?(Prism::TrueNode)
      end
      return if kind == :decimal && !value.finite?
      [kind, value]
    end

    def build(node, path, depth)
      @count += 1
      raise Invalid, "Native collection exceeds complexity limit" if depth > MAX_DEPTH || @count > MAX_NODES
      if (pair = scalar(node))
        kind, value = pair
        text = snippet(node)
        word = (kind == :symbol && !text.start_with?(":", "%s")) ||
          (kind == :string && !text.start_with?('"', "'", "%"))
        @slots[path] = {kind: :leaf, type: kind, range: range(node), word: word}
        return [{kind: :leaf, type: kind, value: value, path: path}, value]
      end
      case node
      when Prism::ArrayNode
        children = node.elements.each_with_index.map { |child, i| build(child, path + [i], depth + 1) }
        tree = {kind: :list, children: children.map(&:first)}
        value = children.map(&:last)
      when Prism::HashNode, Prism::KeywordHashNode
        pairs = node.elements.map { |entry| scalar(entry.key) if entry.is_a?(Prism::AssocNode) }
        if pairs.any?(&:nil?) || pairs.map(&:last).uniq.size != pairs.size
          @complete = false
          return [{kind: :opaque, source: snippet(node)}, nil]
        end
        children = []
        value = {}
        node.elements.each_with_index do |entry, i|
          pair = pairs.fetch(i)
          key = pair.last
          child, v = build(entry.value, path + [i], depth + 1)
          children << {key: key.to_s, key_type: pair.first, child: child}
          value[key] = v
        end
        tree = {kind: :map, entries: children}
      when Prism::RangeNode
        if node.left && node.right && scalar(node.left) && scalar(node.right) &&
           [node.left, node.right].all? { |endpoint| %i[integer decimal].include?(scalar(endpoint).first) }
          children = [node.left, node.right].each_with_index.map { |child, i| build(child, path + [i], depth + 1) }
          return [{kind: :range, exclusive: node.exclude_end?, children: children.map(&:first)}, Range.new(*children.map(&:last), node.exclude_end?)]
        end
        @complete = false
        return [{kind: :opaque, source: snippet(node)}, nil]
      when Prism::CallNode
        if node.receiver.nil? && node.block.nil? && @calls.include?(node.name)
          @complete = false # Never replace a computed expression as a literal collection.
          children = (node.arguments&.arguments || []).each_with_index.map { |child, i| build(child, path + [i], depth + 1) }
          return [{kind: :call, name: node.name, children: children.map(&:first)}, nil]
        end
        @complete = false
        return [{kind: :opaque, source: snippet(node)}, nil]
      when Prism::NilNode
        return [{kind: :nil}, nil]
      else
        @complete = false
        return [{kind: :opaque, source: snippet(node)}, nil]
      end
      # Structural replacement is deliberately unavailable for keyword-hash
      # nodes (would alter call syntax), trivia, or partially opaque trees.
      if !node.is_a?(Prism::KeywordHashNode) && @complete && Prism.parse(snippet(node)).comments.empty?
        @slots[path] = {kind: :collection, range: range(node), shape: tree[:kind]}
        tree[:collection] = {path: path, source: snippet(node)}
      end
      [tree, value]
    end
  end
end
