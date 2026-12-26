# frozen_string_literal: true

module Crucible
  # Trusted language-definition DSLs. Their outputs are immutable contracts;
  # authored project source is still parsed as data by Source, never evaluated.
  def self.vocabulary(&block)
    builder = VocabularyBuilder.new
    builder.instance_eval(&block)
    Vocabulary.new(builder.data)
  end

  class VocabularyBuilder
    attr_reader :data

    def initialize = @data = {}

    def semantic(name, &block)
      name = name.to_sym
      raise Invalid, "Duplicate relationship concept #{name}" if data.key?(name)
      builder = RelationshipConceptBuilder.new
      builder.instance_eval(&block)
      data[name] = builder.compile
    end
  end

  class RelationshipConceptBuilder
    def initialize
      @data = {many: false, required: true, kind: :reference, attributes: {}, match: :all}
    end

    def references(*types)
      raise Invalid, "Expected reference targets" if types.empty?
      raise Invalid, "Duplicate concept references" if @data.key?(:target)
      @data[:target] = types.length == 1 ? types.first.to_sym : types.map(&:to_sym)
    end

    def role(name)
      raise Invalid, "Duplicate concept role" if @data.key?(:semantic)
      raise Invalid, "Unknown dependency role #{name}" unless DependencyGraph::ROLES.include?(name)
      @data[:semantic] = name
    end

    def collection = @data[:many] = true
    def optional = @data[:required] = false
    def alternatives = @data[:match] = :any

    def kind(name)
      raise Invalid, "Unknown relationship kind #{name}" unless %i[reference membership containment connection].include?(name)
      @data[:kind] = name
    end

    def attribute(name, type, **metadata)
      name = name.to_sym
      raise Invalid, "Duplicate concept attribute #{name}" if @data[:attributes].key?(name)
      @data[:attributes][name] = {type: type.to_sym, **metadata}
    end

    def compile
      raise Invalid, "Relationship concept needs a reference target" unless @data.key?(:target)
      targets = Array(@data[:target])
      raise Invalid, "Duplicate concept targets" unless targets.uniq == targets
      if @data[:match] == :any && (!@data[:many] || !DependencyGraph::INPUT_ROLES.include?(@data[:semantic]))
        raise Invalid, "Alternatives need a collection of dependency inputs"
      end
      Crucible.freeze_tree(@data)
    end
  end

  class Vocabulary
    attr_reader :semantics

    def initialize(semantics)
      @semantics = Crucible.freeze_tree(semantics)
      freeze
    end

    def fetch(name)
      semantics.fetch(name.to_sym) { raise Invalid, "Unknown relationship concept #{name}" }
    end
  end

  # Separates the expression of a projection from its lower-level storage
  # contract. No view configuration is duplicated in authored game records.
  class ProjectionBuilder
    attr_reader :data

    def initialize
      @data = {roles: DependencyGraph::ROLES, adjacent_by: []}
    end

    def processes(*types) = set(:processes, types)
    def focus(*types) = set(:focus, types)
    def roles(*names) = @data[:roles] = names

    def peers(&block)
      builder = PeerBuilder.new
      builder.instance_eval(&block)
      @data[:adjacent_by] = builder.fields
    end

    def compile
      unless %i[processes focus].all? { |name| @data.key?(name) }
        raise Invalid, "Projection needs processes and focus"
      end
      Crucible.freeze_tree(@data)
    end

    private

    def set(name, value)
      raise Invalid, "Duplicate projection #{name}" if @data.key?(name)
      @data[name] = value
    end
  end

  class PeerBuilder
    attr_reader :fields
    def initialize = @fields = []
    def same(*names) = @fields.concat(names)
  end

  # Grammar is an optional source adapter for the canonical semantic model.
  # A compact entry maps positional literal arguments into one member of a
  # many-valued relationship. Canonical spelling remains available for explicit
  # empty lists and full-collection replacements.
  def self.grammar(domain, &block)
    builder = GrammarBuilder.new(domain)
    builder.instance_eval(&block)
    Grammar.new(domain, builder.data, native_records: builder.native_records,
      native_fields: builder.native_fields, native_analyses: builder.native_analyses)
  end

  class GrammarBuilder
    attr_reader :data, :native_records, :native_fields, :native_analyses

    def initialize(domain)
      @domain = domain
      @data = {}
      @native_records = {}
      @native_fields = {}
      @native_analyses = {}
    end

    # Opt-in bridge for an existing Ruby-shaped DSL. Only declared
    # literal and bounded numeric expression slots are writable; surrounding code is never executed.
    def native_record(type, token: type, form: :keywords, within: nil, receiver: nil, identity: :argument,
                      record_receiver: nil, positions: [])
      definition = @domain.definition(type)
      unless %i[keywords block].include?(form) && %i[argument parent ordinal singleton].include?(identity) &&
             [type, token].all? { |name| name.is_a?(Symbol) } &&
             (within.nil? || within.is_a?(Symbol) || (within.is_a?(Array) && within.size.between?(1, 8) && within.all? { |name| name.is_a?(Symbol) })) &&
             (receiver.nil? || (within && receiver.is_a?(String))) &&
             (identity != :parent || within) &&
             (record_receiver.nil? || record_receiver.is_a?(String)) &&
             positions.is_a?(Array) && positions.uniq == positions &&
             positions.all? { |name| definition[:properties].key?(name) } &&
             (positions.empty? || (form == :keywords && identity != :argument)) &&
             definition[:relationships].empty? && !definition[:catalog] &&
             definition[:properties].values.none? { |p| p[:catalog] }
        raise Invalid, "Invalid native record mapping"
      end
      raise Invalid, "Duplicate native record mapping #{type}" if native_records.key?(type)
      native_records[type] = {token: token, form: form, within: within, receiver: receiver, identity: identity}
      native_records[type][:record_receiver] = record_receiver if record_receiver
      native_records[type][:positions] = positions unless positions.empty?
    end

    def native_field(type, field, view: :tree, repeated: false, samples: [], calls: [])
      @domain.definition(type)
      unless field.is_a?(Symbol) && %i[tree weights dialogue path formula].include?(view) &&
             [true, false].include?(repeated) && (!repeated || view != :formula) &&
             samples.is_a?(Array) && samples.size <= 128 && calls.is_a?(Array) && calls.size <= 8 &&
             calls.uniq == calls && calls.all? { |name| name.is_a?(Symbol) } && (calls.empty? || view == :tree)
        raise Invalid, "Invalid native field binding"
      end
      if view == :formula
        unless !samples.empty? && samples.all? { |row| row.is_a?(Hash) && !row.empty? &&
              row.keys.all? { |key| key.is_a?(Symbol) } && samples.first.is_a?(Hash) &&
              row.keys.size == samples.first.keys.size && (row.keys - samples.first.keys).empty? &&
              row.values.all? { |value| value.is_a?(Numeric) && value.real? && value.finite? } }
          raise Invalid, "Formula requires bounded named numeric sample inputs"
        end
      elsif !samples.empty?
        raise Invalid, "Only formula fields use named samples"
      end
      key = [type, field]
      raise Invalid, "Duplicate native field #{key.inspect}" if native_fields.key?(key)
      native_fields[key] = {view: view, repeated: repeated, samples: samples}
      native_fields[key][:calls] = calls unless calls.empty?
    end

    def native_analysis(name, kind:, records:, fields:, unit: "", samples: [], defaults: {})
      types = Array(records)
      required = {timeline: %i[start], capped_linear: %i[base numerator denominator cap]}[kind]
      allowed = kind == :timeline ? %i[start finish label] : required
      unless name.is_a?(Symbol) && required && !types.empty? && types.uniq == types &&
             fields.is_a?(Hash) && (required - fields.keys).empty? && (fields.keys - allowed).empty? &&
             types.all? { |type| fields.values.all? { |field| @domain.definition(type)[:properties].key?(field) } } &&
             unit.is_a?(String) && samples.is_a?(Array) && samples.size <= 128 &&
             samples.all? { |value| value.is_a?(Integer) && value.between?(0, 1_000_000) } &&
             defaults.is_a?(Hash) && (defaults.keys - fields.keys).empty? &&
             defaults.values.all? { |value| value.is_a?(Numeric) && value.real? && value.finite? } &&
             (kind == :timeline ? samples.empty? : !samples.empty?)
        raise Invalid, "Invalid native analysis binding"
      end
      raise Invalid, "Duplicate native analysis #{name}" if native_analyses.key?(name)
      native_analyses[name] = {kind: kind, records: types, fields: fields, unit: unit, samples: samples, defaults: defaults}
    end

    def declaration(type, &block)
      type = type.to_sym
      raise Invalid, "Duplicate grammar declaration #{type}" if data.key?(type)
      builder = DeclarationGrammarBuilder.new(@domain.definition(type))
      builder.instance_eval(&block)
      data[type] = builder.data
    end
  end

  class DeclarationGrammarBuilder
    attr_reader :data

    def initialize(definition)
      @definition = definition
      @data = {}
    end

    # Alias a conventional single-literal field.
    def field(token, into:)
      canonical = into.to_sym
      unless @definition[:properties].key?(canonical) || @definition[:relationships].key?(canonical)
        raise Invalid, "Unknown grammar field #{canonical}"
      end
      add(token, {kind: :field, field: canonical})
    end

    # Map a repeated compact call to a single relationship entry.
    def entry(token, into:, &block)
      canonical = into.to_sym
      descriptor = @definition[:relationships].fetch(canonical) { raise Invalid, "Unknown grammar relationship #{canonical}" }
      raise Invalid, "Compact entries require a collection" unless descriptor[:many]
      builder = EntryGrammarBuilder.new
      builder.instance_eval(&block)
      paths = builder.paths
      keywords = builder.keywords
      attributes = descriptor.fetch(:attributes, {})
      target_path = attributes.empty? ? [] : [:target]
      expected = [[:target]] + attributes.keys.map { |name| [:attributes, name] }
      required = [[:target]] + attributes.filter_map { |name, spec| [:attributes, name] if spec.fetch(:required, true) }
      bindings = paths + keywords.map { |name| [:attributes, name] }
      unless bindings.uniq == bindings && (required - bindings).empty? && (bindings - expected).empty? &&
             keywords.all? { |name| /\A[a-z_][a-zA-Z0-9_]*\z/.match?(name.to_s) }
        raise Invalid, "Invalid compact entry arguments for #{canonical}"
      end
      paths = paths.map { |path| path == [:target] ? target_path : path }
      spec = {kind: :entry, field: canonical, paths: paths, attributed: !attributes.empty?}
      spec[:keywords] = keywords unless keywords.empty?
      add(token, spec)
    end

    private

    def add(token, spec)
      token = token.to_sym
      unless /\A[a-z_][a-zA-Z0-9_]*\z/.match?(token.to_s)
        raise Invalid, "Invalid grammar token"
      end
      if data.key?(token) || @definition[:properties].key?(token) || @definition[:relationships].key?(token)
        raise Invalid, "Grammar token collides with canonical field #{token}"
      end
      data[token] = spec
    end
  end

  class EntryGrammarBuilder
    attr_reader :paths, :keywords
    def initialize
      @paths = []
      @keywords = []
    end
    def target = @paths << [:target]
    def attribute(name) = @paths << [:attributes, name.to_sym]
    def keyword(name) = @keywords << name.to_sym
  end

  class Grammar
    attr_reader :domain, :declarations, :native_records, :native_fields, :native_analyses

    def initialize(domain, declarations, native_records: {}, native_fields: {}, native_analyses: {})
      if !native_records.empty? && !declarations.empty?
        raise Invalid, "Native and canonical source grammars cannot be mixed"
      end
      @domain = domain
      @declarations = Crucible.freeze_tree(declarations)
      @native_records = Crucible.freeze_tree(native_records)
      unless native_fields.keys.all? { |type, _| native_records.key?(type) } &&
             native_analyses.values.all? { |analysis| (analysis[:records] - native_records.keys).empty? }
        raise Invalid, "Native field and analysis bindings need native records"
      end
      native_fields.each do |(type, _), binding|
        if binding[:repeated] && native_records.fetch(type)[:form] != :block
          raise Invalid, "Repeated native fields require a block record"
        end
      end
      @native_fields = Crucible.freeze_tree(native_fields)
      @native_analyses = Crucible.freeze_tree(native_analyses)
      freeze
    end

    def native? = !native_records.empty?

    def resolve(type, token)
      declarations.fetch(type, {}).fetch(token, nil)
    end
  end
end
