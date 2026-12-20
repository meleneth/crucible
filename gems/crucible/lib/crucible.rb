# frozen_string_literal: true

require "json"

module Crucible
  VERSION = "0.1.0"
  class Invalid < ArgumentError; end

  def self.freeze_tree(value)
    case value
    when Hash
      value.to_h { |k, v| [freeze_tree(k), freeze_tree(v)] }.freeze
    when Array
      value.map { |v| freeze_tree(v) }.freeze
    when String
      value.dup.freeze
    when Symbol, Numeric, TrueClass, FalseClass, NilClass
      value
    else
      raise Invalid, "Unsupported data: #{value.class}"
    end
  end

  def self.domain(name, vocabulary: nil, &block)
    builder = DomainBuilder.new(name, vocabulary: vocabulary)
    builder.instance_eval(&block)
    builder.compile
  end

  class DomainBuilder
    def initialize(name, vocabulary: nil)
      @vocabulary = vocabulary
      @name = name.to_sym
      @definitions = {}
      @types = {}
      @dependency_views = {}
    end

    def semantic_type(name, base:, **metadata)
      insert(@types, name, {base: base.to_sym, **metadata})
    end

    def definition(name, &block)
      builder = DefinitionBuilder.new(@vocabulary)
      builder.instance_eval(&block)
      insert(@definitions, name, builder.data)
    end

    def catalog(name, &block)
      builder = DefinitionBuilder.new(@vocabulary)
      builder.property(:display, :string)
      builder.instance_eval(&block) if block
      insert(@definitions, name, builder.data.merge(catalog: true))
    end

    def dependency_view(name, processes:, focus:, roles: DependencyGraph::ROLES, adjacent_by: [])
      insert(@dependency_views, name, {
        processes: Array(processes).map(&:to_sym),
        focus: Array(focus).map(&:to_sym),
        roles: Array(roles).map(&:to_sym),
        adjacent_by: Array(adjacent_by).map(&:to_sym)
      })
    end

    def projection(name, &block)
      builder = ProjectionBuilder.new
      builder.instance_eval(&block)
      dependency_view(name, **builder.compile)
    end

    def compile
      Domain.new(name: @name, types: @types, definitions: @definitions,
                 dependency_views: @dependency_views, relationship_semantics: @vocabulary&.semantics || {})
    end

    private

    def insert(collection, name, value)
      name = name.to_sym
      raise Invalid, "Duplicate declaration: #{name}" if collection.key?(name)
      collection[name] = value
    end
  end

  class DefinitionBuilder
    attr_reader :data

    def initialize(vocabulary = nil)
      @vocabulary = vocabulary
      @data = {properties: {}, relationships: {}, operations: {}}
    end

    def property(name, type, **metadata)
      field(name, :properties, {type: type.to_sym, **metadata})
    end

    def classification(name, catalog: name, required: true)
      property(name, :symbol, catalog: catalog, required: required)
    end

    def relationship(name, target:, many: false, required: true, kind: :reference, attributes: {},
                     semantic: nil, match: :all, concept: nil)
      unless %i[reference membership containment connection].include?(kind)
        raise Invalid, "Unknown relationship kind #{kind}"
      end
      targets = target.is_a?(Array) ? target.map(&:to_sym) : target.to_sym
      if targets.is_a?(Array) && (targets.empty? || targets.uniq != targets)
        raise Invalid, "Expected distinct target definitions"
      end
      fields = attributes.to_h do |key, descriptor|
        spec = descriptor.is_a?(Hash) ? descriptor : {type: descriptor}
        [key.to_sym, spec.merge(type: spec.fetch(:type).to_sym)]
      end
      spec = {target: targets, many: many, required: required, kind: kind, attributes: fields}
      if semantic
        raise Invalid, "Unknown dependency role #{semantic}" unless DependencyGraph::ROLES.include?(semantic)
        unless match == :all || (match == :any && many && DependencyGraph::INPUT_ROLES.include?(semantic))
          raise Invalid, "Invalid dependency match #{match}"
        end
        spec.merge!(semantic: semantic, match: match)
      elsif match != :all
        raise Invalid, "Dependency match needs a semantic role"
      end
      spec[:concept] = concept if concept
      field(name, :relationships, spec)
    end

    # Compose a named relationship concept without repeating its contract.
    def uses(name, concept)
      spec = @vocabulary&.fetch(concept) || raise(Invalid, "No relationship vocabulary")
      relationship(name, **spec, concept: concept.to_sym)
    end

    %i[consumes requires cost capability produces unlocks].each do |role|
      define_method(role) do |name, concept|
        spec = @vocabulary&.fetch(concept) || raise(Invalid, "No relationship vocabulary")
        raise Invalid, "Concept #{concept} is not #{role}" unless spec[:semantic] == role
        uses(name, concept)
      end
    end

    def operation(name, inputs: {}, outputs: {})
      add(:operations, name, {inputs: inputs, outputs: outputs})
    end

    private

    def field(name, category, value)
      name = name.to_sym
      if @data[:properties].key?(name) || @data[:relationships].key?(name)
        raise Invalid, "Duplicate field: #{name}"
      end
      add(category, name, value)
    end

    def add(category, name, value)
      name = name.to_sym
      raise Invalid, "Duplicate #{category}: #{name}" if @data[category].key?(name)
      @data[category][name] = value
    end
  end

  class Domain
    BUILTINS = %i[integer decimal string boolean symbol].freeze
    attr_reader :schema

    def initialize(name:, types:, definitions:, dependency_views: {}, relationship_semantics: {})
      spec = {version: 1, name: name, types: types, definitions: definitions}
      spec[:dependency_views] = dependency_views unless dependency_views.empty?
      spec[:relationship_semantics] = relationship_semantics unless relationship_semantics.empty?
      @schema = Crucible.freeze_tree(spec)
      types.each do |name, descriptor|
        validate_descriptor!(resolve_type(name), descriptor)
      end
      definitions.each_value do |definition|
        if definition[:catalog]
          display = definition[:properties][:display]
          unless display && display.fetch(:required, true) && resolve_type(display[:type])[:base] == :string &&
                 definition[:relationships].empty? && definition[:operations].empty? &&
                 definition[:properties].values.none? { |property| property.key?(:catalog) }
            raise Invalid, "Catalog entries may only declare scalar properties"
          end
        end
        definition[:properties].each_value do |p|
          type = resolve_type(p.fetch(:type))
          validate_descriptor!(type, p)
          next unless p.key?(:catalog)
          catalog = definitions[p[:catalog]]
          unless type[:base] == :symbol && catalog && catalog[:catalog]
            raise Invalid, "Classification requires a symbol property and a declared catalog"
          end
        end
        definition[:relationships].each_value do |r|
          unless [true, false].include?(r[:many]) && [true, false].include?(r[:required])
            raise Invalid, "Relationship cardinality and required flag must be boolean"
          end
          r.fetch(:attributes, {}).each_value { |descriptor| validate_descriptor!(resolve_type(descriptor.fetch(:type)), descriptor) }
          Array(r[:target]).each do |target|
            raise Invalid, "Unknown target #{target}" unless definitions.key?(target)
          end
        end
        definition[:operations].each_value do |op|
          %i[inputs outputs].each { |direction| op.fetch(direction).each_value { |type| resolve_type(type) } }
        end
      end
      dependency_views.each_value { |view| DependencyGraph.validate_view!(self, view) }
      freeze
    end

    def validate_descriptor!(type, descriptor)
      if descriptor.key?(:required) && ![true, false].include?(descriptor[:required])
        raise Invalid, "Required flag must be boolean"
      end
      limits = type.merge(descriptor)
      %i[minimum maximum].each do |bound|
        next unless limits.key?(bound)
        value = limits[bound]
        unless %i[integer decimal].include?(type[:base]) && value.is_a?(Numeric) && value.real? && value.finite?
          raise Invalid, "Expected numeric #{bound} on numeric type"
        end
      end
      if limits.key?(:minimum) && limits.key?(:maximum) && limits[:minimum] > limits[:maximum]
        raise Invalid, "Minimum exceeds maximum"
      end
    end
    private :validate_descriptor!

    def catalogs = schema[:definitions].keys.select { |name| schema[:definitions][name][:catalog] }.freeze

    def dependency_view(name)
      schema.fetch(:dependency_views, {}).fetch(name.to_sym) { raise Invalid, "Unknown dependency view #{name}" }
    end

    def resolve_type(name, seen = [])
      name = name.to_sym
      return {base: name} if BUILTINS.include?(name)
      raise Invalid, "Cyclic type #{name}" if seen.include?(name)
      type = @schema[:types].fetch(name) { raise Invalid, "Unknown type #{name}" }
      resolve_type(type.fetch(:base), seen + [name]).merge(type.reject { |k, _| k == :base })
    end

    def definition(name)
      @schema[:definitions].fetch(name.to_sym) { raise Invalid, "Unknown definition #{name}" }
    end

    def to_json(*args)
      @schema.to_json(*args)
    end

    def check_value(value, descriptor)
      type = resolve_type(descriptor.fetch(:type))
      return false unless case type.fetch(:base)
      when :integer then value.is_a?(Integer)
      when :decimal then value.is_a?(Numeric) && value.real? && value.finite?
      when :string then value.is_a?(String)
      when :symbol then value.is_a?(Symbol)
      when :boolean then value == true || value == false
      end
      [type, descriptor].all? do |bounds|
        (!bounds.key?(:minimum) || value >= bounds[:minimum]) &&
          (!bounds.key?(:maximum) || value <= bounds[:maximum])
      end
    end
  end

  class Workspace
    attr_reader :domain, :records

    # Keys are [definition, identity]; relationship values are target identities.
    def initialize(domain, records = {})
      @domain = domain
      @records = Crucible.freeze_tree(records)
      validate!
      freeze
    end

    # Changes are applied together; a failed transaction leaves this snapshot intact.
    def transaction(changes)
      updated = @records.dup
      changes.each { |key, value| value.nil? ? updated.delete(key) : updated[key] = value }
      self.class.new(domain, updated)
    end

    # Monomorphic fields retain symbol IDs; polymorphic fields use [type, id].
    def targets_for(value, relationship)
      entries_for(value, relationship).map { |entry| entry[:target] }
    end

    def entries_for(value, relationship)
      return [] if value.nil?
      entries = relationship[:many] ? value : [value]
      unless entries.is_a?(Array)
        raise Invalid, "Expected a collection of references"
      end
      target = relationship[:target]
      entries.map do |entry|
        attributes = relationship.fetch(:attributes, {})
        values = {}
        unless attributes.empty?
          unless entry.is_a?(Hash) && (entry.keys - %i[target attributes]).empty? && entry.key?(:target)
            raise Invalid, "Expected attributed reference"
          end
          values = entry.fetch(:attributes, {})
          unless values.is_a?(Hash) && (values.keys - attributes.keys).empty?
            raise Invalid, "Unknown edge attributes"
          end
          attributes.each do |name, descriptor|
            if values.key?(name)
              raise Invalid, "Invalid edge attribute #{name}" unless domain.check_value(values[name], descriptor)
            elsif descriptor.fetch(:required, true)
              raise Invalid, "Missing edge attribute #{name}"
            end
          end
          entry = entry[:target]
        end
        identity = if target.is_a?(Array)
          unless entry.is_a?(Array) && entry.size == 2 &&
                 target.include?(entry.first) && entry.last.is_a?(Symbol)
            raise Invalid, "Expected a typed reference"
          end
          entry
        else
          raise Invalid, "Expected a reference identity" unless entry.is_a?(Symbol)
          [target, entry]
        end
        {target: identity, attributes: values}
      end
    end

    def edges_from(key, kind: nil)
      record = records.fetch(key) { raise Invalid, "Unknown record #{key.inspect}" }
      domain.definition(key.first)[:relationships].flat_map do |name, relationship|
        next [] if kind && relationship[:kind] != kind
        entries_for(record[name], relationship).map do |entry|
          {source: key, field: name, kind: relationship[:kind], **entry}
        end
      end
    end

    def references_to(type, id)
      records.keys.flat_map do |key|
        edges_from(key).filter_map do |edge|
          {source: key, field: edge[:field]} if edge[:target] == [type, id]
        end.uniq
      end
    end

    def dependency_graph(name)
      DependencyGraph.new(self, domain.dependency_view(name))
    end

    # Directed traversal, stable in declaration/member order; never includes root.
    def reachable_from(key, kind:)
      records.fetch(key) { raise Invalid, "Unknown record #{key.inspect}" }
      visited = {key => true}
      queue = [key]
      result = []
      until queue.empty?
        edges_from(queue.shift, kind: kind).each do |edge|
          target = edge[:target]
          next if visited[target]
          visited[target] = true
          result << target
          queue << target
        end
      end
      Crucible.freeze_tree(result)
    end

    private def validate_containment!
      # Only containment must be acyclic; membership and travel may be cyclic.
      records.each_key do |key|
        reachable_from(key, kind: :containment).each do |child|
          if edges_from(child, kind: :containment).any? { |edge| edge[:target] == key }
            raise Invalid, "Containment cycle at #{key.inspect}"
          end
        end
        if edges_from(key, kind: :containment).any? { |edge| edge[:target] == key }
          raise Invalid, "Self containment at #{key.inspect}"
        end
      end
    end

    def validate!
      records.each do |key, record|
        unless key.is_a?(Array) && key.size == 2 && key.all? { |part| part.is_a?(Symbol) }
          raise Invalid, "Record key must be [definition, identity] symbols"
        end
        definition = domain.definition(key.first)
        properties = definition[:properties]
        relationships = definition[:relationships]
        unless record.is_a?(Hash) && (record.keys - properties.keys - relationships.keys).empty?
          raise Invalid, "Unknown fields or invalid record #{key.inspect}"
        end
        properties.each do |name, descriptor|
          unless record.key?(name)
            raise Invalid, "Missing #{name}" if descriptor.fetch(:required, true)
            next
          end
          raise Invalid, "Invalid #{name}" unless domain.check_value(record[name], descriptor)
          if definition[:catalog] && name == :display && record[name].strip.empty?
            raise Invalid, "Catalog display name cannot be blank"
          end
          if descriptor[:catalog] && !records.key?([descriptor[:catalog], record[name]])
            raise Invalid, "Missing classification #{descriptor[:catalog]}:#{record[name]}"
          end
        end
        relationships.each do |name, descriptor|
          value = record[name]
          if value.nil?
            raise Invalid, "Missing #{name}" if descriptor[:required]
            next
          end
          targets_for(value, descriptor).each do |target|
            raise Invalid, "Missing target #{target.inspect}" unless records.key?(target)
          end
        end
      end
      validate_containment!
      true
    end
  end

  class Affordances
    def initialize
      @entries = {}
    end

    def register(name, semantic:, provides:)
      raise Invalid, "Duplicate affordance #{name}" if @entries.key?(name)
      @entries[name] = Crucible.freeze_tree({semantic: semantic, provides: provides})
      self
    end

    def describe(domain, descriptor)
      Crucible.freeze_tree(resolve(domain, descriptor).map do |name|
        {name: name, **@entries.fetch(name)}
      end)
    end

    def resolve(domain, descriptor)
      semantics = if descriptor.key?(:type)
        semantic = descriptor.fetch(:type)
        [semantic, domain.resolve_type(semantic).fetch(:base)]
      else
        descriptor.values_at(:concept, :semantic, :kind).compact
      end
      @entries.filter_map do |name, entry|
        name if semantics.include?(entry[:semantic])
      end.freeze
    end
  end
end

require_relative "crucible/dependency_graph"
require_relative "crucible/language"
require_relative "crucible/workbench"
require_relative "crucible/modifiers"
require_relative "crucible/labs"
require_relative "crucible/weighted_pool"

require_relative "crucible/meta_source"

require_relative "crucible/meta_language"
require_relative "crucible/meta_document"
