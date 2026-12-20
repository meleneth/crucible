# frozen_string_literal: true

module Crucible
  # Trusted presentation contracts over existing semantic projections. The
  # compiler does not own selection state, project records, or source edits.
  def self.workbench(name, domain:, affordances: nil, &block)
    builder = WorkbenchBuilder.new(name, domain, affordances)
    builder.instance_eval(&block)
    builder.compile
  end

  class WorkbenchBuilder
    def initialize(name, domain, affordances)
      @name = name.to_sym
      @domain = domain
      @affordances = affordances
      @views = {}
    end

    def view(name, projection:, &block)
      name = name.to_sym
      raise Invalid, "Duplicate workbench view #{name}" if @views.key?(name)
      @domain.dependency_view(projection)
      builder = WorkbenchViewBuilder.new(projection)
      builder.instance_eval(&block)
      @views[name] = builder.compile
    end

    def compile
      raise Invalid, "Workbench needs a view" if @views.empty?
      contracts = @domain.schema[:definitions].to_h do |type, definition|
        fields = definition[:properties].merge(definition[:relationships])
        [type, fields.to_h { |name, descriptor| [name, @affordances ? @affordances.describe(@domain, descriptor) : []] }]
      end
      Workbench.new(@domain, {version: 1, name: @name, views: @views, affordances: contracts})
    end
  end

  class WorkbenchViewBuilder
    PANEL_KINDS = %i[dependency_graph content_inspector coverage_matrix audit_panel].freeze

    def initialize(projection)
      @projection = projection.to_sym
      @panels = {}
      @shared = false
    end

    PANEL_KINDS.each do |kind|
      define_method(kind) do |name = kind|
        name = name.to_sym
        raise Invalid, "Duplicate workbench panel #{name}" if @panels.key?(name)
        @panels[name] = {kind: kind}
      end
    end

    def synchronize_selection
      @shared = true
    end

    def compile
      raise Invalid, "Workbench view needs panels" if @panels.empty?
      if @shared && @panels.size < 2
        raise Invalid, "Shared selection needs multiple panels"
      end
      Crucible.freeze_tree({projection: @projection, panels: @panels, shared_selection: @shared})
    end
  end

  class Workbench
    attr_reader :domain, :schema

    def initialize(domain, schema)
      @domain = domain
      @schema = Crucible.freeze_tree(schema)
      freeze
    end

    # Project the same immutable Source revision into linked view data. The
    # caller owns transient selections/seeds and can recompute without edits.
    def snapshot(source, selections: {}, seeds: {}, catalog: false)
      unless source.domain.equal?(domain)
        raise Invalid, "Workbench belongs to another domain"
      end
      view_names = schema.fetch(:views).keys
      unless selections.is_a?(Hash) && seeds.is_a?(Hash) &&
             (selections.keys - view_names).empty? && (seeds.keys - view_names).empty?
        raise Invalid, "Unknown workbench view state"
      end

      views = schema.fetch(:views).to_h do |name, definition|
        graph = source.workspace.dependency_graph(definition[:projection])
        initial = seeds.fetch(name, [])
        unless initial.is_a?(Array) && initial.all? { |id| source.workspace.records.key?(id) }
          raise Invalid, "Unknown starting resource"
        end
        # A record may be an entity in one projection and a process in
        # another. Shared seeds enable entities only, never a process.
        applicable = initial.select { |id| graph.nodes.include?(id) && !graph.processes.include?(id) }
        ignored = initial - applicable
        selected = selections[name]
        if selected && !source.workspace.records.key?(selected)
          raise Invalid, "Unknown selected node #{selected.inspect}"
        end
        report = graph.report(seeds: applicable)
        panels = definition[:panels].to_h do |id, panel|
          kind = panel.fetch(:kind)
          data = case kind
          when :dependency_graph then report[:graph]
          when :coverage_matrix then {rows: report[:coverage]}
          when :audit_panel then report[:audit].merge(ignored_seeds: ignored)
          when :content_inspector then inspect_record(source, graph, selected, report[:audit])
          end
          state = {kind: kind, data: data}
          if definition[:shared_selection] || kind == :content_inspector
            state[:selected] = selected
          end
          state[:selection_key] = name if definition[:shared_selection]
          [id, state]
        end
        view = {projection: definition[:projection], selected: selected,
                shared_selection: definition[:shared_selection], ignored_seeds: ignored, panels: panels}
        if catalog
          # The authoring inspector is available independently of analysis panel layout.
          view[:analysis] = report[:audit].merge(ignored_seeds: ignored)
          keys = source.workspace.records.keys.sort_by { |key| key.map(&:to_s) }
          view[:inspectors] = keys.map { |key| {id: key, data: inspect_record(source, graph, key, report[:audit])} }
        end
        [name, view]
      end
      Crucible.freeze_tree({version: schema[:version], name: schema[:name], revision: source.revision, views: views})
    end

    private

    def inspect_record(source, graph, key, audit)
      return {record: nil} unless key
      definition = domain.definition(key.first)
      in_projection = graph.nodes.include?(key)
      editors = definition[:relationships].filter_map do |field, descriptor|
        source.member_editor(key, field) if descriptor[:many]
      end
      single_editors = definition[:relationships].filter_map do |field, descriptor|
        source.single_editor(key, field) unless descriptor[:many]
      end
      property_modes = definition[:properties].keys.to_h { |field| [field, source.field_modes(key, field)] }
      {record: {id: key, fields: graph.workspace.records.fetch(key),
                definition: definition, affordances: schema[:affordances].fetch(key.first)},
       member_editors: editors, single_editors: single_editors, property_modes: property_modes, in_projection: in_projection,
       incoming: in_projection ? graph.incoming(key) : [], outgoing: in_projection ? graph.outgoing(key) : [],
       upstream: in_projection ? graph.upstream(key) : [], downstream: in_projection ? graph.downstream(key) : [],
       peers: in_projection ? graph.peers(key) : [], unconnected_peers: in_projection ? graph.unconnected_peers(key) : [],
       progression: audit[:progression].find { |entry| entry[:id] == key },
       reachable: audit[:reachable].include?(key)}
    end
  end
end
