# frozen_string_literal: true

require_relative "editor_composition"
require_relative "query"
require_relative "scenario"
require_relative "production_plan"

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
      builder = WorkbenchViewBuilder.new(projection, domain: @domain)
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

    def initialize(projection, domain:)
      @domain = domain
      @projection = projection.to_sym
      @panels = {}
      @queries = {}
      @plans = {}
      @scenarios = Scenario::Builder.new(domain)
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

    def query(name, from: nil, based_on: nil, &block)
      Query.identifier!(name)
      raise Invalid, "Duplicate query #{name}" if @queries.key?(name)
      builder = Query::Builder.new(from: from, based_on: based_on)
      builder.instance_eval(&block)
      @queries[name] = builder.compile
    end

    def plan(name, **options, &block)
      Query.identifier!(name)
      raise Invalid, "Duplicate production plan #{name}" if @plans.key?(name)
      raise Invalid, "Too many production plans" if @plans.size >= ProductionPlan::MAX_PLANS
      builder = ProductionPlan::Builder.new(@domain, @projection, **options)
      builder.instance_eval(&block)
      @plans[name] = builder.compile
    end

    def parameter(name, type, **options)
      @scenarios.parameter(name, type, **options)
    end

    def scenario(name, values:)
      @scenarios.scenario(name, values: values)
    end

    def sweep(name, **options)
      @scenarios.sweep(name, **options)
    end

    def surface(&block)
      raise Invalid, "Duplicate workbench surface" if @surface
      builder = ProjectSurfaceBuilder.new
      builder.instance_eval(&block)
      @surface = builder.compile(@domain)
    end

    def compile
      scenario_contract = @scenarios.compile
      queries = Query.compile(@queries, @domain, parameters: scenario_contract[:parameters])
      queries.each_value do |query|
        query[:sweeps].each { |name| raise Invalid, "Unknown query sweep #{name}" unless scenario_contract[:sweeps].key?(name) }
      end
      if queries.values.any? { |query| query[:compare_scenarios] } && scenario_contract[:alternatives].size < 2
        raise Invalid, "Query scenario comparison needs an alternative"
      end
      if @surface
        # A composed analytical widget declares its own data requirement.
        # Preserve specifically named panels when both spellings are used.
        requested = []
        visit = lambda do |node|
          widget = node[:widget]
          if node[:query]
            query = queries.fetch(node[:query]) { raise Invalid, "Unknown surface query #{node[:query]}" }
            if widget == :query_groups && !query[:group_by]
              raise Invalid, "Query groups widget requires group_by"
            end
            if widget == :query_compare && !query[:compare_scenarios]
              raise Invalid, "Query comparison widget requires compare_scenarios"
            end
            if widget == :query_sweep && query[:sweeps].empty?
              raise Invalid, "Query sweep widget requires compare_sweep"
            end
            if widget == :classification_matrix && !query[:matrix]
              raise Invalid, "Classification matrix widget requires matrix"
            end
            if widget == :query_summary && query[:aggregates].empty?
              raise Invalid, "Query summary widget requires aggregates"
            end
          end
          if node[:plan] && !@plans.key?(node[:plan])
            raise Invalid, "Unknown surface plan #{node[:plan]}"
          end
          requested << widget if PANEL_KINDS.include?(widget)
          requested << :content_inspector if widget == :record_inspector
          node[:children].each { |child| visit.call(child) }
        end
        visit.call(@surface)
        requested.uniq.each do |kind|
          next if @panels.values.any? { |panel| panel[:kind] == kind }
          raise Invalid, "Conflicting implicit panel #{kind}" if @panels.key?(kind)
          @panels[kind] = {kind: kind}
        end
      end
      raise Invalid, "Workbench view needs panels or a surface" if @panels.empty? && !@surface
      if @shared && @panels.size < 2 && !@surface
        raise Invalid, "Shared selection needs multiple panels"
      end
      Crucible.freeze_tree({projection: @projection, panels: @panels, shared_selection: @shared, surface: @surface, queries: queries, scenarios: scenario_contract, plans: @plans})
    end
  end

  # The nested source syntax is just shorthand for the same editor component
  # records used by the self-describing language lab.
  class ProjectSurfaceBuilder
    def initialize(records = nil, parent = nil)
      @records = records || {[:editor_surface, :project] => {display: "Project design"}}
      @parent = parent
      @position = 0
    end

    def layout(name, binding: :stack, visible: :always, display: nil, &block)
      id = add(name, widget: :layout, binding: binding, visible: visible, display: display)
      self.class.new(@records, id).instance_eval(&block)
    end

    def component(name, widget:, binding:, command: nil, visible: :always, display: nil, definition: nil, query: nil, plan: nil)
      raise Invalid, "Use layout for containers" if widget == :layout
      add(name, widget: widget, binding: binding, command: command, visible: visible, display: display, definition: definition, query: query, plan: plan)
    end

    def compile(domain)
      EditorComposition.project(@records, profile: :project, domain: domain).fetch(:project)
    end

    private

    def add(name, **fields)
      unless name.is_a?(Symbol) && /\A[a-z_][a-zA-Z0-9_]{0,63}\z/.match?(name.to_s)
        raise Invalid, "Invalid component identity"
      end
      key = [:editor_component, name]
      raise Invalid, "Duplicate component #{name}" if @records.key?(key)
      @records[key] = fields.compact.merge(surface: :project, parent: @parent, position: @position)
      @position += 1
      name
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
                shared_selection: definition[:shared_selection], ignored_seeds: ignored, panels: panels, surface: definition[:surface], queries: Query.evaluate(definition[:queries], graph, report, scenarios: definition[:scenarios][:alternatives], sweeps: definition[:scenarios][:sweeps])}
        view[:plans] = definition[:plans].transform_values do |spec|
          ProductionPlan::Expansion.new(spec, graph, reachable: report[:audit][:reachable]).run
        end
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
