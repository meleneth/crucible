# frozen_string_literal: true
require "prism"
require "digest"
require_relative "native_projection"

module Crucible
  # Canonical authoring grammar derived from a domain. Never executes source.
  # Existing arbitrary Ruby DSLs need explicit adapters.
  class Source
    attr_reader :domain, :source, :workspace, :revision, :grammar, :native_report

    def initialize(domain, source, grammar: nil)
      raise Invalid, "Grammar belongs to another domain" if grammar && !grammar.domain.equal?(domain)
      @domain = domain
      @grammar = grammar
      @source = source.dup.freeze
      @revision = Digest::SHA256.hexdigest(@source).freeze
      @ranges = {}
      @declarations = {}
      @identities = {}
      @field_statements = {}
      parsed = Prism.parse(@source)
      raise Invalid, parsed.errors.map(&:message).join("; ") unless parsed.success?
      if native?
        projection = NativeProjection.new(domain, grammar, parsed.value.statements&.body || [], @source,
          literal: method(:literal))
        @native_report = projection.report
        @native_slots = Crucible.freeze_tree(projection.slots)
        @ranges = Crucible.freeze_tree(projection.ranges)
        @workspace = Workspace.new(domain, projection.records)
        @declarations.freeze
        @identities.freeze
        @field_statements.freeze
        freeze
        return
      end
      records = {}
      (parsed.value.statements&.body || []).each do |node|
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
        @identities[key] = [args.first.location.start_offset, args.first.location.end_offset]
        raise Invalid, "Duplicate record #{key.inspect}" if records.key?(key)
        fields = {}
        field_modes = {}
        body = node.block.body
        if body && !body.is_a?(Prism::StatementsNode)
          raise Invalid, "Unsupported definition body"
        end
        (body ? body.body : []).each do |field|
          require_call!(field)
          mapping = grammar&.resolve(type, field.name)
          name = mapping ? mapping[:field] : field.name
          unless definition[:properties].key?(name) || definition[:relationships].key?(name)
            raise Invalid, "Unknown field #{name}"
          end
          values = arguments(field)
          statement = {token: field.name, range: [field.location.start_offset, field.location.end_offset],
                       compact: mapping && mapping[:kind] == :entry}
          (@field_statements[[key, name]] ||= []) << statement
          if mapping && mapping[:kind] == :entry
            if field_modes[name] == :literal || !field.block.nil?
              raise Invalid, "Invalid or mixed compact field #{name}"
            end
            field_modes[name] = :entry
            fields[name] ||= []
            address = [key, name, fields[name].length]
            entry = mapping[:attributed] ? {attributes: {}} : nil
            compact_bindings(values, mapping).each do |path, value|
              parsed_value = literal(value)
              if path.empty?
                entry = parsed_value
              elsif path.first == :target
                entry[:target] = parsed_value
              else
                entry[:attributes][path.last] = parsed_value
              end
              index_literal(value, address + path)
            end
            fields[name] << entry
          else
            raise Invalid, "Duplicate field #{name}" if fields.key?(name)
            raise Invalid, "Expected one literal argument" unless values.size == 1 && field.block.nil?
            field_modes[name] = :literal
            value = values.first
            fields[name] = literal(value)
            index_literal(value, [key, name])
          end
        end
        records[key] = fields
        @declarations[key] = [node.location.start_offset, node.location.end_offset]
      end
      @workspace = Workspace.new(domain, records)
      @ranges = Crucible.freeze_tree(@ranges)
      @declarations = Crucible.freeze_tree(@declarations)
      @identities = Crucible.freeze_tree(@identities)
      @field_statements = Crucible.freeze_tree(@field_statements)
      freeze
    end

    def native? = !!(grammar&.native?)

    # Clients retain this revision alongside projected edge addresses, then
    # submit ordinary Source#edit transactions. Nothing here writes source.
    def dependency_report(name, seeds: [])
      Crucible.freeze_tree(workspace.dependency_graph(name).report(seeds: seeds).merge(revision: revision))
    end

    # Atomic multi-field source replacement. All offsets refer to this revision.
    # Addresses may include array indices and hash keys within existing literals.
    def edit(changes = {}, insert: {}, remove: [], expected_revision: revision)
      raise Invalid, "Stale source revision" unless expected_revision == revision
      if native? && (!insert.empty? || !remove.empty?)
        raise Invalid, "Native imports only support existing literal edits"
      end
      patches = changes.map do |address, value|
        first, last = @ranges.fetch(address) { raise Invalid, "Unknown or unsupported field #{address.inspect}" }
        [first, last, encode(value)]
      end
      remove.each do |key|
        first, last = declaration_range(key)
        patches << [first, last, ""]
      end
      unless insert.empty?
        text = insert.map { |key, fields| encode_declaration(key, fields) }.join("\n")
        prefix = source.empty? || source.end_with?("\n") ? "" : "\n"
        patches << [source.bytesize, source.bytesize, prefix + text]
      end
      apply_patches(patches)
    end

    # Revision-scoped edits of a native AST leaf, pure literal collection, or
    # validated numeric formula. No caller supplies executable code or offsets.
    def edit_native_field(key, field, path:, input:, expected_revision: revision)
      raise Invalid, "Stale source revision" unless expected_revision == revision
      unless native? && path.is_a?(Array) && path.size <= NativeTree::MAX_DEPTH &&
             path.all? { |part| part.is_a?(Integer) && part.between?(0, NativeTree::MAX_NODES) } &&
             input.is_a?(String) && input.valid_encoding? && input.bytesize <= 16_384
        raise Invalid, "Invalid native field edit"
      end
      slot = @native_slots.fetch([key, field, path]) { raise Invalid, "Unknown or opaque native field" }
      replacement = case slot[:kind]
      when :leaf
        value = case slot[:type]
        when :integer then Integer(input, 10, exception: false)
        when :decimal then Float(input, exception: false)
        when :symbol then input.to_sym unless input.empty? || input.bytesize > 256
        when :string then input
        when :boolean then input == "true" ? true : (false if input == "false")
        end
        if value.nil? || (value.is_a?(Float) && !value.finite?)
          raise Invalid, "Invalid literal value"
        end
        if slot[:word]
          unless input.match?(/\A[a-zA-Z0-9_]+\z/)
            raise Invalid, "Word array entries must be simple words; replace the collection for other values"
          end
          input
        else
          encode(value)
        end
      when :collection
        tree = NativeTree.parse_collection(input)
        raise Invalid, "Collection shape cannot change" unless tree.tree[:kind] == slot[:shape]
        input
      when :formula
        node = NativeFormula.parse(input)
        points = NativeFormula.project(node, slot[:samples])
        descriptor = domain.definition(key.first)[:properties][field]
        if descriptor && !points.all? { |point| domain.check_value(point[:value], descriptor) }
          raise Invalid, "Formula samples do not match the declared property type"
        end
        input
      else raise Invalid, "Unknown native edit slot"
      end
      first, last = slot[:range]
      apply_patches([[first, last, replacement]])
    end

    # Write a canonical field or its existing literal without replacing the
    # declaration. New fields require an unambiguous standalone closing line.
    def set_field(key, field, value, expected_revision: revision)
      raise Invalid, "Stale source revision" unless expected_revision == revision
      definition = domain.definition(key.first)
      unless definition[:properties].key?(field) || definition[:relationships].key?(field)
        raise Invalid, "Unknown field"
      end
      record = workspace.records.fetch(key) { raise Invalid, "Unknown record" }
      return edit({[key, field] => value}, expected_revision: expected_revision) if @ranges.key?([key, field])
      raise Invalid, "Native imports only support existing literal edits" if native?
      raise Invalid, "Use the collection member editor" if record.key?(field)
      line = declaration_insertion_line(key)
      text = "#{line[:indent]}#{method_name(field)}(#{encode(value)})#{line[:newline]}"
      apply_patches([[line[:first], line[:last], text]])
    end

    def unset_field(key, field, expected_revision: revision)
      raise Invalid, "Native imports only support existing literal edits" if native?
      raise Invalid, "Stale source revision" unless expected_revision == revision
      definition = domain.definition(key.first)
      descriptor = definition[:properties][field] || definition[:relationships][field]
      raise Invalid, "Unknown or required field" unless descriptor && !descriptor.fetch(:required, true)
      record = workspace.records.fetch(key) { raise Invalid, "Unknown record" }
      return self unless record.key?(field)
      lines = @field_statements.fetch([key, field]).map { |entry| statement_line(*entry[:range]) }
      apply_patches(lines.map { |line| [line[:first], line[:last], ""] })
    end

    # Data-only relationship control contract, shared by creation and editing.
    def relationship_contract(field, relationship)
      attributes = relationship.fetch(:attributes, {}).to_h do |name, descriptor|
        type = domain.resolve_type(descriptor.fetch(:type))
        [name, type.merge(descriptor).merge(required: descriptor.fetch(:required, true))]
      end
      candidates = workspace.records.keys.select { |candidate| Array(relationship[:target]).include?(candidate.first) }
        .sort_by { |candidate| candidate.map(&:to_s) }.map do |candidate|
        label = workspace.records.fetch(candidate)[:display]
        {id: candidate, label: label.is_a?(String) ? label : candidate.last.to_s}
      end
      {field: field, many: relationship[:many], required: relationship[:required],
       attributes: attributes, candidates: candidates}
    end

    def single_editor(key, field)
      relationship = domain.definition(key.first)[:relationships].fetch(field) { raise Invalid, "Unknown relationship" }
      raise Invalid, "Expected single relationship" if relationship[:many]
      record = workspace.records.fetch(key) { raise Invalid, "Unknown record" }
      modes = field_modes(key, field)
      Crucible.freeze_tree(relationship_contract(field, relationship).merge(modes,
        member: workspace.entries_for(record[field], relationship).first))
    end

    def field_modes(key, field)
      return {writable: @ranges.key?([key, field]), removable: false} if native?
      statements = @field_statements.fetch([key, field], [])
      writable = @ranges.key?([key, field])
      if statements.empty?
        begin
          declaration_insertion_line(key)
          writable = true
        rescue Invalid
          writable = false
        end
      end
      removable = begin
        statements.each { |statement| statement_line(*statement[:range]) }
        !statements.empty?
      rescue Invalid
        false
      end
      {writable: writable, removable: removable}
    end

    # Describe structural editing directly from the authored grammar and
    # semantic schema. Consumers do not infer whether a field is editable.
    def member_editor(key, field)
      relationship = domain.definition(key.first)[:relationships].fetch(field) { raise Invalid, "Unknown relationship" }
      raise Invalid, "Expected many relationship" unless relationship[:many]
      record = workspace.records.fetch(key) { raise Invalid, "Unknown record" }
      statements = @field_statements.fetch([key, field], [])
      tokens = (grammar&.declarations&.fetch(key.first, {}) || {}).select do |_, mapping|
        mapping[:kind] == :entry && mapping[:field] == field
      end
      mode = :unavailable
      reason = "Field has no unambiguous editable literal or insertion point"
      if !tokens.empty? && (statements.all? { |entry| entry[:compact] } || record[field] == [])
        begin
          if statements.empty?
            declaration_insertion_line(key)
          else
            statements.each { |statement| statement_line(*statement[:range]) }
          end
          mode = :compact
          reason = nil
        rescue Invalid => error
          reason = error.message
        end
      elsif @ranges.key?([key, field]) && (record[field].is_a?(Array) || record[field].nil?)
        mode = :literal
        reason = nil
      elsif statements.empty? && field_modes(key, field)[:writable]
        mode = :literal
        reason = nil
      end
      token_specs = tokens.map do |token, mapping|
        {name: token, attributes: mapping[:paths].filter_map { |path| path.last if path.first == :attributes } + mapping.fetch(:keywords, [])}
      end
      Crucible.freeze_tree(relationship_contract(field, relationship).merge(
        mode: mode, reason: reason, members: workspace.entries_for(record[field], relationship), tokens: token_specs))
    end

    # Unified structural entry point. Compact calls preserve line trivia;
    # canonical arrays use the established literal replacement contract.
    def replace_members(key, field, members:, expected_revision: revision)
      raise Invalid, "Stale source revision" unless expected_revision == revision
      raise Invalid, "Expected member sequence" unless members.is_a?(Array)
      editor = member_editor(key, field)
      case editor[:mode]
      when :compact
        edit_members(key, field, members: members, expected_revision: expected_revision)
      when :literal
        original = workspace.records.fetch(key)[field] || []
        used = {}
        replacement = members.map do |member|
          if member.is_a?(Integer) && member >= 0 && member < original.size && !used[member]
            used[member] = true
            original.fetch(member)
          elsif member.is_a?(Hash) && member.keys == [:insert]
            member[:insert]
          else
            raise Invalid, "Invalid or repeated member index or insertion"
          end
        end
        set_field(key, field, replacement, expected_revision: expected_revision)
      else
        raise Invalid, editor[:reason]
      end
    end

    # Replace the order of compact calls with a sequence of revision-local
    # existing member indices and explicit {insert: value, token: optional}
    # entries. Omitted indices are deleted. Comments on a member's line move
    # with that member; standalone comments and unrelated statements do not.
    def edit_members(key, field, members:, expected_revision: revision)
      raise Invalid, "Stale source revision" unless expected_revision == revision
      raise Invalid, "Expected member sequence" unless members.is_a?(Array)
      relationship = domain.definition(key.first)[:relationships].fetch(field) { raise Invalid, "Unknown relationship" }
      raise Invalid, "Expected many relationship" unless relationship[:many]
      record = workspace.records.fetch(key) { raise Invalid, "Unknown record" }
      tokens = grammar&.declarations&.fetch(key.first, {})&.select do |_, mapping|
        mapping[:kind] == :entry && mapping[:field] == field
      end
      raise Invalid, "No compact member grammar" if !tokens || tokens.empty?

      statements = @field_statements.fetch([key, field], [])
      compact = statements.all? { |statement| statement[:compact] }
      if !compact && record[field] != []
        raise Invalid, "Use a literal edit for a nonempty canonical collection"
      end
      return self if !compact && members.empty?
      slots = statements.map { |statement| statement_line(*statement[:range]) }
      originals = compact ? slots : []
      template = slots.first || declaration_insertion_line(key)
      used = {}
      replacement_lines = members.map do |member|
        if member.is_a?(Integer)
          unless member >= 0 && member < originals.size && !used[member]
            raise Invalid, "Missing or repeated member index #{member}"
          end
          used[member] = true
          originals[member][:text]
        elsif member.is_a?(Hash) && member.key?(:insert) && (member.keys - %i[insert token]).empty?
          token = member[:token] || (tokens.keys.first if tokens.size == 1)
          mapping = tokens.fetch(token) { raise Invalid, "Select an unambiguous compact entry token" }
          args = compact_arguments(member[:insert], relationship, mapping)
          "#{template[:indent]}#{token} #{args.join(', ')}#{template[:newline]}"
        else
          raise Invalid, "Expected existing member index or insertion"
        end
      end
      replacement_lines.map!(&:b)
      # Preserve explicit empty collection semantics, including required and
      # any-of fields. The canonical grammar is always available.
      if replacement_lines.empty?
        replacement_lines << "#{template[:indent]}#{method_name(field)} []#{template[:newline]}".b
      end

      patches = if slots.empty?
        [[template[:first], template[:last], replacement_lines.join]]
      else
        slots.each_with_index.map do |slot, index|
          replacement = if index == slots.size - 1
            replacement_lines.drop(index).join
          else
            replacement_lines[index] || ""
          end
          [slot[:first], slot[:last], replacement]
        end
      end
      apply_patches(patches)
    end

    # Select a unique member by its typed target, not its collection position.
    def member_address(key, field, target, *path)
      relationship = domain.definition(key.first)[:relationships].fetch(field) { raise Invalid, "Unknown relationship" }
      raise Invalid, "Expected many relationship" unless relationship[:many]
      record = workspace.records.fetch(key) { raise Invalid, "Unknown record" }
      entries = workspace.entries_for(record[field], relationship)
      matches = entries.each_index.select { |index| entries[index][:target] == target }
      raise Invalid, "Member missing or ambiguous" unless matches.size == 1
      Crucible.freeze_tree([key, field, matches.first, *path])
    end

    # Rename one authored identity and all typed references to it. Ordinary
    # symbol-valued properties, comments and unrelated types are untouched.
    def rename(key, new_id, expected_revision: revision)
      raise Invalid, "Native imports cannot safely rename references in opaque Ruby" if native?
      raise Invalid, "Stale source revision" unless expected_revision == revision
      raise Invalid, "Expected symbol identity" unless new_id.is_a?(Symbol)
      first, last = @identities.fetch(key) { raise Invalid, "Unknown declaration" }
      return self if key.last == new_id
      raise Invalid, "Identity already exists" if workspace.records.key?([key.first, new_id])
      patches = [[first, last, encode(new_id)]]
      workspace.records.each do |source_key, record|
        domain.definition(source_key.first)[:properties].each do |field, property|
          next unless property[:catalog] == key.first && record[field] == key.last
          from, to = @ranges.fetch([source_key, field]) { raise Invalid, "Unsupported classification address" }
          patches << [from, to, encode(new_id)]
        end
        domain.definition(source_key.first)[:relationships].each do |field, relationship|
          workspace.entries_for(record[field], relationship).each_with_index do |entry, index|
            next unless entry[:target] == key
            address = [source_key, field]
            address << index if relationship[:many]
            address << :target unless relationship.fetch(:attributes, {}).empty?
            address << 1 if relationship[:target].is_a?(Array)
            from, to = @ranges.fetch(address) { raise Invalid, "Unsupported reference address" }
            patches << [from, to, encode(new_id)]
          end
        end
      end
      apply_patches(patches)
    end

    private def apply_patches(patches)
      ordered = patches.sort_by { |first, last, _| [first, last] }
      ordered.each_cons(2) do |left, right|
        raise Invalid, "Overlapping source edits" if left[1] > right[0] || left[0] == right[0]
      end
      candidate = source.b.dup
      ordered.reverse_each do |first, last, replacement|
        candidate[first...last] = replacement.b
      end
      self.class.new(domain, candidate.force_encoding(source.encoding), grammar: grammar)
    end

    def field_range(key, field, *path)
      @ranges.fetch([key, field, *path]) { raise Invalid, "Unknown field or nested value" }
    end

    def declaration_range(key)
      @declarations.fetch(key) { raise Invalid, "Unknown declaration" }
    end

    private

    # Whole-line ownership is intentionally conservative. Semicolon-separated
    # statements, inline declaration bodies, and other shared trivia fail safe.
    def statement_line(first, last)
      bytes = source.b
      beginning = first.zero? ? 0 : (bytes.rindex("\n", first - 1) || -1) + 1
      newline_at = bytes.index("\n", last)
      ending = newline_at ? newline_at + 1 : bytes.bytesize
      indent = bytes.byteslice(beginning...first)
      suffix = bytes.byteslice(last...(newline_at || ending))
      unless indent.match?(/\A[ \t]*\z/) && suffix.match?(/\A[ \t]*(?:#[^\r\n]*)?\r?\z/)
        raise Invalid, "Compact structural edits require standalone statement lines"
      end
      raise Invalid, "Expected newline after member statement" unless newline_at
      text = bytes.byteslice(beginning...ending)
      {first: beginning, last: ending, text: text, indent: indent,
       newline: text.end_with?("\r\n") ? "\r\n" : "\n"}
    end

    def declaration_insertion_line(key)
      first, last = declaration_range(key)
      bytes = source.b
      unless bytes.byteslice(last - 3, 3) == "end"
        raise Invalid, "Compact insertion requires a multiline do/end declaration"
      end
      closing = last - 3
      beginning = closing.zero? ? 0 : (bytes.rindex("\n", closing - 1) || -1) + 1
      indent = bytes.byteslice(beginning...closing)
      unless beginning > first && indent.match?(/\A[ \t]*\z/)
        raise Invalid, "Expected standalone declaration closing line"
      end
      # Prefer existing field indentation and newline convention.
      statement = @field_statements.find { |(record_key, _), _| record_key == key }&.last&.first
      style = statement && statement_line(*statement[:range])
      {first: beginning, last: beginning, indent: style ? style[:indent] : indent + "  ",
       newline: style ? style[:newline] : (bytes.include?("\r\n") ? "\r\n" : "\n")}
    end

    # Split keyword AST nodes from positional literals, retaining value offsets
    # for source-preserving edits. Never evaluate keyword expressions.
    def compact_bindings(values, mapping)
      keyword_nodes = {}
      if values.last.is_a?(Prism::KeywordHashNode)
        values.last.elements.each do |entry|
          raise Invalid, "Expected literal keyword argument" unless entry.is_a?(Prism::AssocNode)
          key = literal(entry.key)
          unless mapping.fetch(:keywords, []).include?(key) && !keyword_nodes.key?(key)
            raise Invalid, "Unknown or duplicate compact keyword #{key.inspect}"
          end
          keyword_nodes[key] = entry.value
        end
        values = values[0...-1]
      end
      unless values.size == mapping[:paths].size
        raise Invalid, "Invalid compact positional arguments"
      end
      mapping[:paths].zip(values) + keyword_nodes.map { |key, node| [[:attributes, key], node] }
    end

    def compact_arguments(value, relationship, mapping)
      workspace.entries_for([value], relationship)
      keywords = mapping.fetch(:keywords, [])
      if mapping[:attributed]
        attributes = value.fetch(:attributes, {})
        positional = mapping[:paths].filter_map { |path| path.last if path.first == :attributes }
        unless (positional - attributes.keys).empty? && (attributes.keys - positional - keywords).empty?
          raise Invalid, "Compact token cannot express the supplied attributes"
        end
      end
      positional_arguments = mapping[:paths].map do |path|
        encode(path.empty? ? value : value.dig(*path))
      end
      keyword_arguments = keywords.filter_map do |key|
        "#{key}: #{encode(attributes[key])}" if attributes.key?(key)
      end
      positional_arguments + keyword_arguments
    end

    def index_literal(node, address)
      @ranges[address] = [node.location.start_offset, node.location.end_offset]
      case node
      when Prism::ArrayNode
        node.elements.each_with_index { |child, index| index_literal(child, address + [index]) }
      when Prism::HashNode
        node.elements.each do |entry|
          index_literal(entry.value, address + [literal(entry.key)])
        end
      end
    end

    def encode_declaration(key, fields)
      unless key.is_a?(Array) && key.size == 2 && key.all? { |part| part.is_a?(Symbol) }
        raise Invalid, "Expected [definition, identity]"
      end
      type, id = key
      domain.definition(type)
      unless fields.is_a?(Hash)
        raise Invalid, "Expected field map"
      end
      lines = ["#{method_name(type)} #{encode(id)} do"]
      fields.each do |name, value|
        lines << "  #{method_name(name)}(#{encode(value)})"
      end
      (lines + ["end", ""]).join("\n")
    end

    def method_name(name)
      unless name.is_a?(Symbol) && /\A[a-z_][a-zA-Z0-9_]*\z/.match?(name.to_s)
        raise Invalid, "Unsupported declaration or field name"
      end
      name.to_s
    end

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
