# frozen_string_literal: true

module Crucible
  # Revision-local structured editing over meta-source. Syntax is checked
  # immediately, while semantic compilation is a distinct explicit preview.
  # This allows drafts such as a new definition with unfinished fields.
  class MetaDocument
    include MetaSyntax
    MAX_NODES = 1024
    attr_reader :source, :revision

    def initialize(source)
      nodes = parse_meta_syntax(source)
      @index = {}
      @tree = project(nodes, :root, [])
      freeze
    end

    def self.handle(payload)
      raise Invalid, "Expected meta-DSL request" unless payload.is_a?(Hash)
      document = new(payload["source"])
      if payload["operation"]
        document = document.edit(payload["operation"], expected_revision: payload["expected_revision"])
      end
      {ok: true, editor: document.snapshot}
    rescue Invalid => error
      {ok: false, error: error.message}
    end

    def snapshot
      Crucible.freeze_tree({source: source, revision: revision, tree: @tree, language: MetaLanguage.catalog,
                            choices: choice_projection})
    end

    # Input values are individual literal source strings, never interpolated
    # into executable code. Path indices identify nodes only in this digest.
    def edit(operation, expected_revision:)
      raise Invalid, "Stale meta-DSL revision" unless revision == expected_revision
      raise Invalid, "Expected meta-DSL operation" unless operation.is_a?(Hash)
      case operation["kind"]
      when "replace"
        entry = entry_at(operation["path"])
        node = entry.fetch(:node)
        header = header_for(entry.fetch(:spec), operation)
        first = node.location.start_offset
        last = node.block ? node.block.location.start_offset : node.location.end_offset
        bytes = source.b.byteslice(first...last)
        unless !bytes.include?("\n") && !bytes.include?("\r") && !bytes.include?("#")
          raise Invalid, "Edit multiline or commented declaration headers in source"
        end
        header += " " if node.block
        patch(first, last, header)
      when "remove"
        node = entry_at(operation["path"]).fetch(:node)
        line = whole_line(node.location.start_offset, node.location.end_offset)
        patch(line[:first], line[:last], "")
      when "insert"
        parent_path = operation["path"]
        if parent_path == []
          context = :root
          line = {first: source.bytesize, last: source.bytesize, indent: "", newline: newline_style}
          prefix = source.empty? || source.end_with?("\n") ? "" : line[:newline]
        else
          parent = entry_at(parent_path)
          context = parent.fetch(:spec)[:child]
          raise Invalid, "Declaration has no child context" unless context
          line = insertion_line(parent.fetch(:node))
          prefix = ""
        end
        choices = MetaLanguage.catalog[:contexts].fetch(context).fetch(:declarations)
        spec = choices.values.find { |candidate| candidate[:token].to_s == operation["token"] }
        raise Invalid, "Unknown declaration in this context" unless spec
        header = line[:indent] + header_for(spec, operation)
        text = if spec[:child]
          header + " do" + line[:newline] + line[:indent] + "end" + line[:newline]
        else
          header + line[:newline]
        end
        patch(line[:first], line[:last], prefix + text)
      else
        raise Invalid, "Unknown meta-DSL operation"
      end
    end

    private

    def project(nodes, context, parent, depth = 0)
      raise Invalid, "Meta-DSL nesting exceeds limit" if depth > MetaSource::MAX_DEPTH
      declarations = MetaLanguage.catalog[:contexts].fetch(context).fetch(:declarations)
      nodes.each_with_index.map do |node, index|
        check_call!(node, declarations.keys)
        spec = declarations.fetch(node.name)
        arguments(node) # the same literal restrictions as the compiler
        path = parent + [index]
        @index[path] = {node: node, spec: spec, context: context}
        raise Invalid, "Too many meta-DSL declarations" if @index.size > MAX_NODES
        args = node.arguments&.arguments || []
        keyword_node = args.last.is_a?(Prism::KeywordHashNode) ? args.last : nil
        args = args[0...-1] if keyword_node
        children = body(node, required: !spec[:child].nil?)
        {path: path, token: node.name, context: context, line: node.location.start_line,
         arguments: args.map { |arg| source_slice(arg) },
         keywords: keyword_node ? keyword_node.elements.to_h { |entry| [literal(entry.key), source_slice(entry.value)] } : {},
         argument_shapes: args.map { |arg| literal_shape(arg) },
         keyword_shapes: keyword_node ? keyword_node.elements.to_h { |entry| [literal(entry.key), literal_shape(entry.value)] } : {},
         children: spec[:child] ? project(children, spec[:child], path, depth + 1) : []}
      end
    end

    # Providers run over syntax rather than a compiled domain so the editor
    # remains useful while a user is in the middle of changing the contract.
    def choice_projection
      providers = MetaLanguage.catalog.fetch(:choice_providers)
      identities = @index.keys.to_h do |path|
        node = @index.fetch(path).fetch(:node)
        first = node.arguments&.arguments&.first
        [path, first.is_a?(Prism::SymbolNode) ? literal(first) : nil]
      end
      matches = lambda do |path, selector|
        entry = @index.fetch(path)
        selector && entry[:context] == selector[:context] && entry[:node].name == selector[:token]
      end
      ancestor = lambda do |path, selector|
        path.length.downto(1).map { |length| path.first(length) }.find { |prefix| matches.call(prefix, selector) }
      end
      keywords = @index.to_h { |path, entry| [path, arguments(entry.fetch(:node)).last] }
      global = {}
      scoped = {}
      providers.each do |id, provider|
        candidates = @index.keys.select { |path| provider[:sources].any? { |selector| matches.call(path, selector) } }
        if provider[:binding_scope]
          path_scope = provider[:binding_scope] == provider[:source_scope] && !provider[:binding_keyword]
          by_owner = candidates.group_by do |path|
            owner = ancestor.call(path, provider[:source_scope])
            path_scope ? owner : identities[owner]
          end
          lookup = {}
          if provider[:follow_scope]
            @index.keys.each do |path|
              next unless matches.call(path, provider[:binding_scope])
              container = ancestor.call(path, provider[:follow_scope])
              lookup[[container, identities[path]]] ||= path if identities[path]
            end
          end
          owners_for = lambda do |binding|
            if provider[:follow_all]
              owners = []
              while binding && !owners.include?(binding)
                owners << binding
                ref = keywords.fetch(binding)[provider[:follow_keyword]]
                container = ancestor.call(binding, provider[:follow_scope])
                binding = ref.is_a?(Symbol) ? lookup[[container, ref]] : nil
              end
              return owners
            end
            return [path_scope ? binding : identities[binding]].compact unless provider[:binding_keyword]
            seen = {}
            while binding && !seen[binding]
              seen[binding] = true
              args = keywords.fetch(binding)
              owner = args[provider[:binding_keyword]]
              return [owner] if owner.is_a?(Symbol)
              break unless provider[:follow_keyword] && args[provider[:follow_keyword]].is_a?(Symbol)
              container = ancestor.call(binding, provider[:follow_scope])
              binding = lookup[[container, args[provider[:follow_keyword]]]]
            end
            []
          end
          @index.keys.each do |path|
            binding = ancestor.call(path, provider[:binding_scope])
            next unless binding
            owners = owners_for.call(binding)
            values = owners.flat_map { |owner| by_owner.fetch(owner, []) }.filter_map { |candidate| identities[candidate] }
            (scoped[path.join(".")] ||= {})[id] = (provider[:literals] + values).uniq.sort.map(&:inspect)
          end
        else
          global[id] = (provider[:literals] + candidates.filter_map { |path| identities[path] }).uniq.sort.map(&:inspect)
        end
      end
      # An authored provider can union other providers without adding
      # special knowledge of query fields to the syntax editor.
      memo = {}
      combined = lambda do |id, path|
        memo.fetch([id, path]) do
          own = scoped.fetch(path, {}).fetch(id, global.fetch(id, []))
          values = own + providers.fetch(id)[:includes].flat_map { |ref| combined.call(ref, path) }
          memo[[id, path]] = values.uniq.sort
        end
      end
      merged_global = global.dup
      merged_scoped = scoped.transform_values(&:dup)
      providers.each do |id, provider|
        next if provider[:includes].empty?
        merged_global[id] = combined.call(id, nil)
        scoped.each_key do |path|
          values = combined.call(id, path)
          merged_scoped[path][id] = values if values != merged_global[id] || scoped[path].key?(id)
        end
      end
      {global: merged_global, scoped: merged_scoped}
    end

    def literal_shape(node)
      case node
      when Prism::ArrayNode
        {kind: :list, items: node.elements.map { |element| literal_shape(element) }}
      when Prism::HashNode
        {kind: :map, entries: node.elements.map { |entry| {key: literal(entry.key).inspect, value: literal_shape(entry.value)} }}
      else
        {kind: :literal, value: source_slice(node)}
      end
    end

    def source_slice(node)
      source.byteslice(node.location.start_offset...node.location.end_offset)
    end

    def entry_at(path)
      unless path.is_a?(Array) && !path.empty? && path.all? { |part| part.is_a?(Integer) && part >= 0 }
        raise Invalid, "Expected revision-local meta-DSL path"
      end
      @index.fetch(path) { raise Invalid, "Unknown meta-DSL declaration" }
    end

    def header_for(spec, operation)
      args = operation.fetch("arguments", [])
      kwargs = operation.fetch("keywords", {})
      unless args.is_a?(Array) && kwargs.is_a?(Hash) && args.size + kwargs.size <= 64
        raise Invalid, "Expected bounded declaration arguments"
      end
      rendered = args.map { |value| encode_literal(parse_literal(value)) }
      kwargs.each do |name, value|
        unless name.is_a?(String) && /\A[a-z_][a-zA-Z0-9_]*\z/.match?(name)
          raise Invalid, "Expected keyword identifier"
        end
        rendered << "#{name}: #{encode_literal(parse_literal(value))}"
      end
      [spec[:token].to_s, rendered.empty? ? nil : rendered.join(", ")].compact.join(" ")
    end

    def parse_literal(value)
      unless value.is_a?(String) && value.bytesize <= 4096
        raise Invalid, "Expected bounded literal source"
      end
      parsed = Prism.parse(value)
      nodes = parsed.value.statements&.body || []
      raise Invalid, "Expected one literal expression" unless parsed.success? && nodes.size == 1
      literal(nodes.first)
    end

    def encode_literal(value)
      case value
      when Array then "[" + value.map { |part| encode_literal(part) }.join(", ") + "]"
      when Hash then "{" + value.map { |name, part| "#{encode_literal(name)} => #{encode_literal(part)}" }.join(", ") + "}"
      else value.inspect
      end
    end

    def newline_style = source.include?("\r\n") ? "\r\n" : "\n"

    def whole_line(first, last)
      bytes = source.b
      beginning = first.zero? ? 0 : (bytes.rindex("\n", first - 1) || -1) + 1
      newline_at = bytes.index("\n", last)
      ending = newline_at ? newline_at + 1 : bytes.bytesize
      indent = bytes.byteslice(beginning...first)
      suffix = bytes.byteslice(last...(newline_at || ending))
      unless indent.match?(/\A[ \t]*\z/) && suffix.match?(/\A[ \t]*(?:#[^\r\n]*)?\r?\z/)
        raise Invalid, "Structural edits require standalone declaration lines"
      end
      {first: beginning, last: ending, indent: indent, newline: newline_style}
    end

    def insertion_line(node)
      first = node.location.start_offset
      last = node.location.end_offset
      unless source.b.byteslice(last - 3, 3) == "end"
        raise Invalid, "Insertion requires a multiline do/end block"
      end
      line = whole_line(last - 3, last)
      raise Invalid, "Expected standalone closing line" unless line[:first] > first
      line.merge(last: line[:first], indent: line[:indent] + "  ")
    end

    def patch(first, last, text)
      candidate = source.b.dup
      candidate[first...last] = text.b
      self.class.new(candidate.force_encoding(source.encoding))
    end
  end
end
