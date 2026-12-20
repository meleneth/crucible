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
    CONDITIONS = %i[always current stale selected can_insert].freeze

    def self.project(records)
      surfaces = records.filter_map { |(type, id), fields| [id, fields] if type == :editor_surface }.to_h
      components = records.filter_map { |(type, id), fields| [id, fields] if type == :editor_component }.to_h
      raise Invalid, "Editor composition exceeds component limit" if components.size > MAX_COMPONENTS
      components.each do |id, fields|
        unless surfaces.key?(fields[:surface]) && PRIMITIVES.fetch(fields[:widget], []).include?([fields[:binding], fields[:command]]) &&
               CONDITIONS.include?(fields[:visible]) && fields[:position].is_a?(Integer) && fields[:position] >= 0
          raise Invalid, "Invalid editor component #{id}: widget, binding, command or visibility"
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
          fields.slice(:widget, :binding, :command, :visible, :display, :submit, :confirmation).merge(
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
