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

  def self.domain(name, &block)
    builder = DomainBuilder.new(name)
    builder.instance_eval(&block)
    builder.compile
  end

  class DomainBuilder
    def initialize(name)
      @name = name.to_sym
      @definitions = {}
      @types = {}
    end

    def semantic_type(name, base:, **metadata)
      insert(@types, name, {base: base.to_sym, **metadata})
    end

    def definition(name, &block)
      builder = DefinitionBuilder.new
      builder.instance_eval(&block)
      insert(@definitions, name, builder.data)
    end

    def compile
      Domain.new(name: @name, types: @types, definitions: @definitions)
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

    def initialize
      @data = {properties: {}, relationships: {}, operations: {}}
    end

    def property(name, type, **metadata)
      field(name, :properties, {type: type.to_sym, **metadata})
    end

    def relationship(name, target:, many: false, required: true)
      field(name, :relationships, {target: target.to_sym, many: many, required: required})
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

    def initialize(name:, types:, definitions:)
      @schema = Crucible.freeze_tree({version: 1, name: name, types: types, definitions: definitions})
      types.each_key { |name| resolve_type(name) }
      definitions.each_value do |definition|
        definition[:properties].each_value { |p| resolve_type(p.fetch(:type)) }
        definition[:relationships].each_value do |r|
          raise Invalid, "Unknown target #{r[:target]}" unless definitions.key?(r[:target])
        end
        definition[:operations].each_value do |op|
          %i[inputs outputs].each { |direction| op.fetch(direction).each_value { |type| resolve_type(type) } }
        end
      end
      freeze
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

    def references_to(type, id)
      records.flat_map do |key, record|
        domain.definition(key.first)[:relationships].filter_map do |name, relationship|
          next unless relationship[:target] == type
          next unless Array(record[name]).include?(id)
          {source: key, field: name}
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
        end
        relationships.each do |name, descriptor|
          value = record[name]
          if value.nil?
            raise Invalid, "Missing #{name}" if descriptor[:required]
            next
          end
          if descriptor[:many] != value.is_a?(Array)
            raise Invalid, "Invalid cardinality for #{name}"
          end
          Array(value).each do |id|
            raise Invalid, "Missing target #{id}" unless records.key?([descriptor[:target], id])
          end
        end
      end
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

    def resolve(domain, descriptor)
      semantic = descriptor.fetch(:type)
      base = domain.resolve_type(semantic).fetch(:base)
      @entries.filter_map do |name, entry|
        name if [semantic, base].include?(entry[:semantic])
      end.freeze
    end
  end
end

require_relative "crucible/modifiers"
require_relative "crucible/labs"
