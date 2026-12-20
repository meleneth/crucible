# frozen_string_literal: true

module Crucible
  # Compile ordinary editor records to a bounded, data-only component tree.
  # The renderer implements these primitives; authored records cannot invent
  # handlers, execute code, select arbitrary DOM nodes or bypass AST validation.
  module EditorComposition
    MAX_COMPONENTS = 64
    MAX_DEPTH = 12
    # Compatible [binding, command] pairs constitute the primitive ABI.
    PRIMITIVES = {
      layout: [[:stack, nil], [:detail, nil]],
      message: [[:none, nil]],
      action: [[:draft, :inspect], [:selection, :remove]],
      tree: [[:tree, :select]],
      summary: [[:selection, nil]],
      form: [[:selection, :replace]],
      picker: [[:children, :insert]]
    }.freeze
    PROJECT_PRIMITIVES = {
      layout: [[:stack, nil], [:detail, nil], [:columns, nil]],
      message: [[:none, nil]],
      record_list: [[:records, :select], [:query, :select]],
      query_table: [[:query, :select]],
      query_count: [[:query, nil]],
      query_groups: [[:query, nil]],
      query_summary: [[:query, nil]],
      query_compare: [[:query, nil]],
      query_sweep: [[:query, nil]],
      production_plan: [[:plan, nil]],
      production_pacing: [[:plan, nil]],
      record_create: [[:definitions, :create]],
      record_inspector: [[:record, :edit_record]],
      record_properties: [[:record, :edit_properties]],
      record_relationships: [[:record, :edit_relationships]],
      record_progression: [[:record, nil]],
      dependency_graph: [[:graph, :select]],
      coverage_matrix: [[:coverage, :select]],
      audit_panel: [[:audit, nil]],
      starting_resources: [[:seeds, :change_seeds]],
      category_editor: [[:categories, :edit_categories]]
    }.freeze
    FILTERABLE = %i[record_list record_create record_inspector record_properties record_relationships record_progression].freeze
    CONDITIONS = %i[always current stale selected can_insert].freeze

    def self.project(records, profile: :meta, domain: nil)
      unless profile == :meta || (profile == :project && domain.is_a?(Domain))
        raise Invalid, "Invalid editor composition profile"
      end
      primitives = profile == :project ? PROJECT_PRIMITIVES : PRIMITIVES
      surfaces = records.filter_map { |(type, id), fields| [id, fields] if type == :editor_surface }.to_h
      components = records.filter_map { |(type, id), fields| [id, fields] if type == :editor_component }.to_h
      raise Invalid, "Editor composition exceeds component limit" if components.size > MAX_COMPONENTS
      components.each do |id, fields|
        unless surfaces.key?(fields[:surface]) && primitives.fetch(fields[:widget], []).include?([fields[:binding], fields[:command]]) &&
               CONDITIONS.include?(fields[:visible]) && fields[:position].is_a?(Integer) && fields[:position] >= 0
          raise Invalid, "Invalid editor component #{id}: widget, binding, command or visibility"
        end
        if fields[:binding] == :query
          unless profile == :project && fields[:query].is_a?(Symbol) && !fields.key?(:definition)
            raise Invalid, "Query binding requires a named query and no definition filter"
          end
        elsif fields.key?(:query)
          raise Invalid, "Query requires query binding"
        end
        if fields[:binding] == :plan
          unless profile == :project && fields[:plan].is_a?(Symbol) && !fields.key?(:definition) && !fields.key?(:query)
            raise Invalid, "Plan binding requires a named plan and no definition filter"
          end
        elsif fields.key?(:plan)
          raise Invalid, "Plan requires plan binding"
        end
        if fields.key?(:definition)
          unless profile == :project && FILTERABLE.include?(fields[:widget]) && domain.schema[:definitions].key?(fields[:definition])
            raise Invalid, "Invalid editor definition filter for #{id}"
          end
          catalog_definitions = domain.schema[:definitions].values.flat_map do |definition|
            definition[:properties].values.filter_map { |property| property[:catalog] }
          end
          if catalog_definitions.include?(fields[:definition])
            raise Invalid, "Use category_editor for catalog definitions"
          end
        end
        if profile == :project && fields[:visible] == :can_insert
          raise Invalid, "Invalid project editor visibility for #{id}"
        end
        parent = components[fields[:parent]]
        if %i[display submit confirmation].any? { |field| fields.key?(field) && !fields[field].is_a?(String) }
          raise Invalid, "Invalid editor component text for #{id}"
        end
        if fields[:parent] && (!parent || parent[:surface] != fields[:surface] || parent[:widget] != :layout)
          raise Invalid, "Invalid editor component parent for #{id}"
        end
        if %i[message action tree picker form].include?(fields[:widget]) && fields[:display].to_s.strip.empty?
          raise Invalid, "Editor component #{id} needs a display label"
        end
        if fields[:widget] == :picker && fields[:submit].to_s.strip.empty?
          raise Invalid, "Editor picker #{id} needs a submit label"
        end
        if fields[:command] == :remove && fields[:confirmation].to_s.strip.empty?
          raise Invalid, "Editor removal #{id} needs confirmation"
        end
      end
      projected = surfaces.to_h do |id, _|
        owned = components.select { |_, fields| fields[:surface] == id }
        by_parent = owned.group_by { |_, fields| fields[:parent] }
        roots = by_parent.fetch(nil, [])
        unless roots.size == 1 && roots.first.last[:widget] == :layout && roots.first.last[:visible] == :always
          raise Invalid, "Editor surface #{id} needs one always-visible layout root"
        end
        visited = {}
        visit = lambda do |(component_id, fields), depth|
          raise Invalid, "Editor composition exceeds nesting limit" if depth > MAX_DEPTH
          raise Invalid, "Cyclic editor component #{component_id}" if visited[component_id]
          visited[component_id] = true
          children = by_parent.fetch(component_id, [])
          positions = children.map { |_, child| child[:position] }
          raise Invalid, "Duplicate editor sibling positions" unless positions.uniq == positions
          ordered = children.sort_by { |_, child| child[:position] }
          fields.slice(:widget, :binding, :command, :visible, :display, :submit, :confirmation, :definition, :query, :plan).merge(
            id: component_id, children: ordered.map { |child| visit.call(child, depth + 1) })
        end
        root = visit.call(roots.first, 0)
        raise Invalid, "Unreachable or cyclic editor components in #{id}" unless visited.size == owned.size
        [id, root]
      end
      Crucible.freeze_tree(projected)
    end
  end
end
