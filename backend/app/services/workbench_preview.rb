# frozen_string_literal: true

require "crucible"
require "crucible/source"
require "crucible/charts"

# Pure validation and projection adapter for the authored contract. The
# ProjectWorkspace service owns persistence; no authored Ruby is evaluated.
class WorkbenchPreview
  MAX_SOURCE_BYTES = 64 * 1024
  MAX_RECORDS = 200
  DEFAULT_SEEDS = [%i[item ore], %i[item coal], %i[milestone smithing_20], %i[milestone forge]].freeze

  def initialize(meta_source: Crucible::Labs.rovlem_meta_source)
    @contract = Crucible::MetaSource.new(meta_source)
    @domain = @contract.domain
    @grammar = @contract.grammar
    @bench = @contract.workbench
    # The current browser shell renders one complete linked dependency view.
    # Fail explicitly rather than accepting a contract the shell cannot render.
    views = @bench.schema.fetch(:views)
    valid = views.size == 1 && views.values.first.fetch(:panels).values.map { |panel| panel[:kind] }.sort ==
      Crucible::WorkbenchViewBuilder::PANEL_KINDS.sort
    raise Crucible::Invalid, "Browser workbench needs one view with all four panel kinds" unless valid
    @view_name, view = views.first
    @projection_name = view.fetch(:projection)
    @graph_panel = view.fetch(:panels).find { |_, panel| panel[:kind] == :dependency_graph }.first
    @catalog_fields = @domain.schema[:definitions].flat_map do |type, definition|
      definition[:properties].filter_map { |field, spec| [type, field, spec[:catalog]] if spec[:catalog] }
    end
    catalogs = @catalog_fields.map(&:last).uniq
    raise Crucible::Invalid, "Browser workbench supports one category catalog" if catalogs.size > 1
    @catalog_definition = catalogs.first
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
    when "category"
      updated = edit_category(document, operation, revision)
    when "members"
      updated = edit_members(document, operation, revision)
    when "create"
      updated = create_record(document, operation, revision)
    when "property"
      updated = edit_property(document, operation, revision)
    when "delete"
      key = resolve_key(document, operation[:id])
      raise Crucible::Invalid, "Use the category editor" if key.first == @catalog_definition
      updated = document.edit(remove: [key], expected_revision: revision)
      initial = initial.reject { |seed| seed == key }
    when "attribute"
      updated = edit_attribute(document, operation, revision)
    when "rename"
      key = resolve_key(document, operation[:id])
      raise Crucible::Invalid, "Use the category editor" if key.first == @catalog_definition
      name = identifier(operation[:value])
      updated = document.rename(key, name, expected_revision: revision)
      initial = initial.map { |seed| seed == key ? [key.first, name] : seed }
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

  def identifier(value)
    unless value.is_a?(String) && /\A[a-z_][a-zA-Z0-9_]{0,63}\z/.match?(value)
      raise Crucible::Invalid, "Use a lowercase identifier with letters, digits or underscores"
    end
    value.to_sym
  end

  def object!(value, allowed)
    unless value.respond_to?(:keys) && (value.keys - allowed).empty?
      raise Crucible::Invalid, "Unexpected or invalid edit fields"
    end
    value
  end

  def decode_value(input, descriptor)
    type = @domain.resolve_type(descriptor.fetch(:type)).fetch(:base)
    value = case type
    when :integer
      Integer(input, 10, exception: false) if input.is_a?(String) && input.bytesize <= 64
    when :decimal
      Float(input, exception: false) if input.is_a?(String) && input.bytesize <= 64
    when :symbol then identifier(input)
    when :string then input if input.is_a?(String) && input.bytesize <= 4096
    when :boolean
      if input == "true" || input == true
        true
      elsif input == "false" || input == false
        false
      end
    end
    unless @domain.check_value(value, descriptor)
      raise Crucible::Invalid, "Invalid #{descriptor[:type]} value"
    end
    value
  end

  def decode_fields(input, descriptors)
    object!(input, descriptors.keys.map(&:to_s))
    descriptors.each_with_object({}) do |(name, descriptor), result|
      if input.key?(name.to_s)
        result[name] = decode_value(input[name.to_s], descriptor)
      end
    end
  end

  def edit_members(document, operation, revision)
    key = resolve_key(document, operation[:id])
    relationships = @domain.definition(key.first)[:relationships]
    field = relationships.keys.find { |name| name.to_s == operation[:field] }
    descriptor = relationships[field]
    unless descriptor && descriptor[:many]
      raise Crucible::Invalid, "Unknown collection relationship"
    end
    members = operation[:members]
    unless members.is_a?(Array) && members.size <= MAX_RECORDS
      raise Crucible::Invalid, "Expected a bounded member sequence"
    end
    entries = members.map do |member|
      next member if member.is_a?(Integer)
      object!(member, %w[insert token])
      inserted = object!(member["insert"], %w[target attributes])
      target = resolve_key(document, inserted["target"])
      unless Array(descriptor[:target]).include?(target.first)
        raise Crucible::Invalid, "Incompatible relationship target"
      end
      target = descriptor[:target].is_a?(Array) ? target : target.last
      attributes = descriptor.fetch(:attributes, {})
      decoded = decode_fields(inserted["attributes"] || {}, attributes)
      value = attributes.empty? ? target : {target: target, attributes: decoded}
      result = {insert: value}
      result[:token] = identifier(member["token"]) if member.key?("token")
      result
    end
    document.replace_members(key, field, members: entries, expected_revision: revision)
  end

  def edit_property(document, operation, revision)
    key = resolve_key(document, operation[:id])
    properties = @domain.definition(key.first)[:properties]
    field = properties.keys.find { |name| name.to_s == operation[:field] }
    raise Crucible::Invalid, "Unknown editable property" unless field
    value = decode_value(operation[:value], properties.fetch(field))
    if catalog_field?(key.first, field)
      require_category!(document, value)
    end
    document.edit({[key, field] => value}, expected_revision: revision)
  end

  def create_record(document, operation, revision)
    type = @domain.schema[:definitions].keys.find { |name| name.to_s == operation[:definition] }
    raise Crucible::Invalid, "Unknown definition" unless type
    definition = @domain.definition(type)
    raise Crucible::Invalid, "Use the category editor" if type == @catalog_definition
    fields = decode_fields(operation[:fields], definition[:properties])
    fields.each { |field, value| require_category!(document, value) if catalog_field?(type, field) }
    if definition[:relationships].values.any? { |descriptor| descriptor[:required] }
      raise Crucible::Invalid, "This definition needs a required relationship; author it in source"
    end
    key = [type, identifier(operation[:value])]
    raise Crucible::Invalid, "Record already exists" if document.workspace.records.key?(key)
    document.edit(insert: {key => fields}, expected_revision: revision)
  end

  # Legacy source can still use implicit category symbols. Declared categories
  # persist even with zero items, and the editor never creates a second taxonomy.
  def category_catalog? = !@catalog_definition.nil?

  def catalog_field?(type, field)
    @catalog_fields.include?([type, field, @catalog_definition])
  end

  def categories(document)
    return [] unless category_catalog?
    records = document.workspace.records
    counts = Hash.new(0)
    records.each do |key, record|
      @catalog_fields.each do |type, field, _|
        counts[record[field]] += 1 if key.first == type && record.key?(field)
      end
    end
    ids = (counts.keys + records.keys.filter_map { |type, id| id if type == @catalog_definition }).uniq.sort_by(&:to_s)
    ids.map do |id|
      declared = records[[@catalog_definition, id]]
      {id: id, display: declared ? declared[:display] : id.to_s.tr("_", " "), declared: !declared.nil?, count: counts[id]}
    end
  end

  def require_category!(document, id)
    raise Crucible::Invalid, "Choose an existing category" unless categories(document).any? { |entry| entry[:id] == id }
  end

  def edit_category(document, operation, revision)
    raise Crucible::Invalid, "No category catalog in this domain" unless category_catalog?
    id = identifier(operation[:value])
    key = [@catalog_definition, id]
    catalog = categories(document)
    existing = catalog.find { |entry| entry[:id] == id }
    case operation[:action]
    when "define"
      unless operation[:display].is_a?(String) && !operation[:display].strip.empty? && operation[:display].bytesize <= 4096
        raise Crucible::Invalid, "Choose a category display name"
      end
      if existing && existing[:declared]
        document.edit({[key, :display] => operation[:display]}, expected_revision: revision)
      else
        document.edit(insert: {key => {display: operation[:display]}}, expected_revision: revision)
      end
    when "rename"
      raise Crucible::Invalid, "Unknown category" unless existing
      new_id = identifier(operation[:new_value])
      return document if new_id == id
      raise Crucible::Invalid, "Category already exists" if catalog.any? { |entry| entry[:id] == new_id }
      changes = document.workspace.records.each_with_object({}) do |(record_key, record), result|
        @catalog_fields.each do |type, field, _|
          result[[record_key, field]] = new_id if record_key.first == type && record[field] == id
        end
      end
      candidate = document.edit(changes, expected_revision: revision)
      if existing[:declared]
        candidate.rename(key, new_id, expected_revision: candidate.revision)
      else
        candidate.edit(insert: {[@catalog_definition, new_id] => {display: existing[:display]}}, expected_revision: candidate.revision)
      end
    when "delete"
      raise Crucible::Invalid, "Unknown declared category" unless existing && existing[:declared]
      raise Crucible::Invalid, "Reassign records before deleting this category" if existing[:count].positive?
      document.edit(remove: [key], expected_revision: revision)
    else
      raise Crucible::Invalid, "Unknown category operation"
    end
  end

  def creation_contract(document)
    @domain.schema[:definitions].reject { |type, _| type == @catalog_definition }.map do |type, definition|
      required_relationships = definition[:relationships].select { |_, descriptor| descriptor[:required] }.keys
      properties = definition[:properties].map do |name, descriptor|
        resolved = @domain.resolve_type(descriptor.fetch(:type))
        property = {name: name, **resolved.merge(descriptor), required: descriptor.fetch(:required, true)}
        property[:choices] = categories(document).map { |entry| {value: entry[:id], label: entry[:display]} } if catalog_field?(type, name)
        property
      end
      {name: type, creatable: required_relationships.empty?, required_relationships: required_relationships,
       properties: properties}
    end
  end

  def edit_attribute(document, operation, revision)
    graph = document.workspace.dependency_graph(@projection_name)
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
    if document.source.bytesize > MAX_SOURCE_BYTES || document.workspace.records.size > MAX_RECORDS
      raise Crucible::Invalid, "Project exceeds workbench source or record limit"
    end
    snapshot = @bench.snapshot(document, seeds: {@view_name => seeds}, catalog: true)
    # The chart gem independently validates renderer input.
    graph = snapshot[:views][@view_name][:panels][@graph_panel][:data]
    {source: document.source, revision: document.revision, meta_source: @contract.source, meta_revision: @contract.revision,
     contract: @contract.schema, category_catalog: @catalog_definition, seeds: seeds, snapshot: snapshot, definitions: creation_contract(document), categories: categories(document),
     chart: Crucible::Charts.graph(@projection_name, **graph)}
  end
end
