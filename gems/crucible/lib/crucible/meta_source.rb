# frozen_string_literal: true
require_relative "meta_syntax"

module Crucible
  # Compile authored Ruby-shaped declarations into the existing trusted builders.
  # Only a closed set of receiverless calls, literal arguments and blocks is
  # interpreted. Neither Ruby eval nor arbitrary method dispatch is involved.
  class MetaSource
    include MetaSyntax
    MAX_BYTES = 64 * 1024
    MAX_DEPTH = 32
    ROOT = %i[vocabulary domain grammar affordances workbench].freeze
    RULES = Crucible.freeze_tree({
      vocabulary: {semantic: :concept},
      concept: {references: nil, role: nil, collection: nil, optional: nil,
                alternatives: nil, kind: nil, attribute: nil},
      domain: {semantic_type: nil, definition: :definition, catalog: :catalog, dependency_view: nil, projection: :projection},
      catalog: {property: nil},
      definition: {property: nil, classification: nil, relationship: nil, uses: nil, consumes: nil,
                   produces: nil, requires: nil, capability: nil, cost: nil,
                   unlocks: nil, operation: nil},
      projection: {processes: nil, focus: nil, roles: nil, peers: :peers},
      peers: {same: nil},
      grammar: {declaration: :declaration, native_record: nil, native_field: nil, native_analysis: nil},
      declaration: {field: nil, entry: :entry},
      entry: {target: nil, attribute: nil, keyword: nil},
      affordances: {register: nil},
      workbench: {view: :view},
      view: WorkbenchViewBuilder::PANEL_KINDS.to_h { |kind| [kind, nil] }.merge(synchronize_selection: nil, surface: :surface, query: :query, parameter: nil, scenario: nil, sweep: nil, plan: :plan),
      plan: {recipe: nil, external: nil},
      query: {where: nil, where_metric: nil, audit: nil, column: nil, metric: nil, order_by: nil, group_by: nil, calculate: nil, aggregate: nil, compare_scenarios: nil, compare_sweep: nil, matrix: nil, expect_cells: nil, exclude_cells: nil},
      surface: {layout: :layout},
      layout: {layout: :layout, component: nil}
    })
    attr_reader :source, :revision, :vocabulary, :domain, :grammar, :workbench

    def initialize(source)
      nodes = parse_meta_syntax(source)
      sections = {}
      nodes.each do |node|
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
      result = {domain: domain.schema, grammar: grammar.declarations, workbench: workbench.schema}
      if grammar.native?
        result[:native_records] = grammar.native_records
        # Use rows rather than array keys at the JSON boundary.
        result[:native_fields] = grammar.native_fields.map { |(type, field), binding| binding.merge(type: type, field: field) }
        result[:native_analyses] = grammar.native_analyses
      end
      Crucible.freeze_tree(result)
    end

    private

    def section_block(sections, name)
      compiler = self
      nodes = sections.fetch(name, [[], []]).last
      proc { compiler.__send__(:apply, self, nodes, name) }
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

  end
end
