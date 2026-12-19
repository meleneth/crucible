# frozen_string_literal: true

require "crucible"
require "crucible/source"
require "crucible/charts"

# Stateless transport for the first authored lab. No record/graph is stored
# separately from the submitted source, and no project Ruby is evaluated.
class WorkbenchPreview
  MAX_SOURCE_BYTES = 64 * 1024
  MAX_RECORDS = 200
  DEFAULT_SEEDS = [%i[item ore], %i[item coal], %i[milestone smithing_20], %i[milestone forge]].freeze

  def initialize
    @domain = Crucible::Labs.rovlem_progression
    @grammar = Crucible::Labs.rovlem_progression_grammar(@domain)
    @bench = Crucible::Labs.rovlem_progression_workbench(@domain)
  end

  def initial
    preview(source: Crucible::Labs.rovlem_compact_source, seeds: DEFAULT_SEEDS.map { |key| key.map(&:to_s) })
  end

  def preview(source:, seeds:)
    document = parse(source)
    response(document, resolve_seeds(document, seeds))
  end

  def edit(source:, seeds:, revision:, operation:)
    document = parse(source)
    raise Crucible::Invalid, "Stale source revision" unless revision == document.revision
    initial = resolve_seeds(document, seeds)
    case operation[:kind]
    when "attribute"
      updated = edit_attribute(document, operation, revision)
    when "rename"
      key = resolve_key(document, operation[:id])
      name = operation[:value]
      unless name.is_a?(String) && /\A[a-z_][a-zA-Z0-9_]{0,63}\z/.match?(name)
        raise Crucible::Invalid, "Use a lowercase identifier with letters, digits or underscores"
      end
      updated = document.rename(key, name.to_sym, expected_revision: revision)
      initial = initial.map { |seed| seed == key ? [key.first, name.to_sym] : seed }
    else
      raise Crucible::Invalid, "Unknown edit operation"
    end
    response(updated, initial)
  end

  private

  def parse(source)
    unless source.is_a?(String) && source.bytesize <= MAX_SOURCE_BYTES && source.valid_encoding?
      raise Crucible::Invalid, "Expected valid source under 64 KiB"
    end
    document = Crucible::Source.new(@domain, source, grammar: @grammar)
    raise Crucible::Invalid, "Preview accepts at most #{MAX_RECORDS} records" if document.workspace.records.size > MAX_RECORDS
    document
  end

  def resolve_key(document, value)
    unless value.is_a?(Array) && value.length == 2 && value.all? { |part| part.is_a?(String) }
      raise Crucible::Invalid, "Expected typed record identity"
    end
    document.workspace.records.keys.find { |key| key.map(&:to_s) == value } ||
      raise(Crucible::Invalid, "Unknown record #{value.inspect}")
  end

  def resolve_seeds(document, values)
    unless values.is_a?(Array) && values.size <= MAX_RECORDS
      raise Crucible::Invalid, "Expected starting resource identities"
    end
    values.map { |value| resolve_key(document, value) }.uniq
  end

  def edit_attribute(document, operation, revision)
    graph = document.workspace.dependency_graph(:production)
    index = operation[:edge]
    unless index.is_a?(Integer) && index >= 0 && index < graph.edges.size
      raise Crucible::Invalid, "Unknown dependency edge"
    end
    edge = graph.edges.fetch(index)
    attr = edge[:attributes].keys.find { |name| name.to_s == operation[:attribute] }
    raise Crucible::Invalid, "Unknown editable edge attribute" unless attr
    key, field = edge[:address]
    descriptor = @domain.definition(key.first)[:relationships][field][:attributes].fetch(attr)
    base = @domain.resolve_type(descriptor.fetch(:type)).fetch(:base)
    input = operation[:value]
    unless input.is_a?(String) && input.bytesize <= 64
      raise Crucible::Invalid, "Expected numeric value"
    end
    value = case base
    when :integer then Integer(input, 10, exception: false)
    when :decimal then Float(input, exception: false)
    end
    unless value && @domain.check_value(value, descriptor)
      raise Crucible::Invalid, "Invalid #{attr} value"
    end
    document.edit({edge[:address] + [:attributes, attr] => value}, expected_revision: revision)
  end

  def response(document, seeds)
    snapshot = @bench.snapshot(document, seeds: {materials: seeds}, catalog: true)
    # The chart gem independently validates renderer input.
    graph = snapshot[:views][:materials][:panels][:dependency_graph][:data]
    {source: document.source, revision: document.revision, seeds: seeds, snapshot: snapshot,
     chart: Crucible::Charts.graph(:production, **graph)}
  end
end
