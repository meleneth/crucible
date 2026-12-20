# frozen_string_literal: true

module Crucible
  # A read-only projection of an immutable Workspace. Edges point from
  # prerequisites to processes, and from processes to products.
  class DependencyGraph
    INPUT_ROLES = %i[consumes requires cost capability].freeze
    OUTPUT_ROLES = %i[produces unlocks].freeze
    ROLES = (INPUT_ROLES + OUTPUT_ROLES).freeze

    attr_reader :workspace, :view, :nodes, :edges, :groups, :processes, :focus

    def self.validate_view!(domain, view)
      %i[processes focus roles adjacent_by].each do |field|
        values = view.fetch(field)
        raise Invalid, "Duplicate dependency #{field}" unless values.uniq == values
      end
      raise Invalid, "Dependency view needs processes, focus and roles" if
        %i[processes focus roles].any? { |field| view[field].empty? }
      unless (view[:roles] - ROLES).empty?
        raise Invalid, "Unknown dependency view roles"
      end
      if (view[:processes] & view[:focus]).any?
        raise Invalid, "Focus and process definitions must be distinct"
      end
      view[:focus].each do |type|
        properties = domain.definition(type)[:properties]
        unless (view[:adjacent_by] - properties.keys).empty?
          raise Invalid, "Unknown adjacency property for #{type}"
        end
      end
      view[:processes].each do |type|
        domain.definition(type)[:relationships].each_value do |relationship|
          next unless view[:roles].include?(relationship[:semantic])
          if OUTPUT_ROLES.include?(relationship[:semantic]) &&
             (Array(relationship[:target]) & view[:processes]).any?
            raise Invalid, "Dependency outputs cannot directly grant a process"
          end
        end
      end
    end

    def initialize(workspace, view)
      @workspace = workspace
      @view = Crucible.freeze_tree(view)
      self.class.validate_view!(workspace.domain, @view)
      keys = workspace.records.keys.sort_by { |key| key.map(&:to_s) }
      @processes = Crucible.freeze_tree(keys.select { |key| view[:processes].include?(key.first) })
      @focus = Crucible.freeze_tree(keys.select { |key| view[:focus].include?(key.first) })
      projected = []
      requirements = {}
      processes.each do |key|
        record = workspace.records.fetch(key)
        requirements[key] = []
        workspace.domain.definition(key.first)[:relationships].each do |field, descriptor|
          role = descriptor[:semantic]
          next unless view[:roles].include?(role)
          next if !descriptor[:required] && record[field].nil?
          entries = workspace.entries_for(record[field], descriptor)
          input = INPUT_ROLES.include?(role)
          if input
            requirements[key] << {field: field, role: role, match: descriptor[:match],
                                  targets: entries.map { |entry| entry[:target] }}
          end
          entries.each_with_index do |entry, index|
            target = entry[:target]
            source, destination = input ? [target, key] : [key, target]
            address = [key, field]
            address << index if descriptor[:many]
            projected << {source: source, target: destination, role: role,
                          match: descriptor[:match], attributes: entry[:attributes],
                          address: address}
          end
        end
      end
      @edges = Crucible.freeze_tree(projected)
      @groups = Crucible.freeze_tree(requirements)
      # Removing the last edge to a milestone must not invalidate its seed.
      types = view[:processes] + view[:focus]
      view[:processes].each do |type|
        workspace.domain.definition(type)[:relationships].each_value do |descriptor|
          types.concat(Array(descriptor[:target])) if view[:roles].include?(descriptor[:semantic])
        end
      end
      @nodes = Crucible.freeze_tree(keys.select { |type, _| types.include?(type) })
      @outgoing = index_edges(:source)
      @incoming = index_edges(:target)
      freeze
    end

    def incoming(key)
      check_node!(key)
      @incoming.fetch(key)
    end

    def outgoing(key)
      check_node!(key)
      @outgoing.fetch(key)
    end

    def upstream(key) = traverse(key, :incoming)
    def downstream(key) = traverse(key, :outgoing)

    # Peers never become dependency edges. Properties must be present on
    # both records; absent metadata is not evidence of a shared category.
    def peers(key)
      check_node!(key)
      return [].freeze unless focus.include?(key)
      record = workspace.records.fetch(key)
      Crucible.freeze_tree(focus.select do |other|
        next false if other == key || other.first != key.first
        candidate = workspace.records.fetch(other)
        view[:adjacent_by].all? do |field|
          record.key?(field) && candidate.key?(field) && record[field] == candidate[field]
        end
      end)
    end

    def unconnected_peers(key)
      Crucible.freeze_tree(peers(key).select { |peer| isolated?(peer) })
    end

    # Same-type, same-category peer coverage for matrix/inspector affordances.
    def coverage
      Crucible.freeze_tree(focus.map do |key|
        {id: key, adjacent: peers(key), unconnected_peers: unconnected_peers(key),
         incoming: incoming(key).size, outgoing: outgoing(key).size,
         upstream: upstream(key).size, downstream: downstream(key).size}
      end)
    end

    # Boolean structural reachability, not inventory or rate simulation.
    # A process is enabled only when every input group is satisfied.
    # Alternative producers are OR by construction.
    def reachability(seeds: [])
      seeds = Array(seeds)
      seeds.each do |key|
        check_node!(key)
        raise Invalid, "Cannot seed a process directly" if processes.include?(key)
      end
      available = seeds.to_h { |key| [key, true] }
      loop do
        size = available.size
        processes.each do |key|
          next if available.key?(key) || !groups.fetch(key).all? { |group| satisfied?(group, available) }
          available[key] = true
          outgoing(key).each do |edge|
            available[edge[:target]] = true if OUTPUT_ROLES.include?(edge[:role])
          end
        end
        break if available.size == size
      end
      blocked = processes.reject { |key| available.key?(key) }.to_h do |key|
        [key, groups.fetch(key).reject { |group| satisfied?(group, available) }]
      end
      Crucible.freeze_tree({reachable: nodes.select { |key| available.key?(key) },
                            unreachable: nodes.reject { |key| available.key?(key) },
                            blocked_processes: blocked})
    end

    # Kosaraju's algorithm with iterative traversals (no Ruby stack limit).
    def cycles
      visited = {}
      order = []
      nodes.each do |root|
        next if visited[root]
        stack = [[root, false]]
        until stack.empty?
          key, exiting = stack.pop
          if exiting
            order << key
          elsif !visited[key]
            visited[key] = true
            stack << [key, true]
            outgoing(key).reverse_each { |edge| stack << [edge[:target], false] }
          end
        end
      end
      assigned = {}
      components = []
      order.reverse_each do |root|
        next if assigned[root]
        component = []
        stack = [root]
        until stack.empty?
          key = stack.pop
          next if assigned[key]
          assigned[key] = true
          component << key
          incoming(key).reverse_each { |edge| stack << edge[:source] }
        end
        if component.size > 1 || outgoing(root).any? { |edge| edge[:target] == root }
          components << component.sort_by { |key| key.map(&:to_s) }
        end
      end
      Crucible.freeze_tree(components.sort_by { |component| component.first.map(&:to_s) })
    end

    def audit(seeds: [])
      result = reachability(seeds: seeds)
      unreachable = result[:unreachable].to_h { |key| [key, true] }
      components = cycles
      Crucible.freeze_tree(result.merge(
        progression: progression_explanations(result, seeds),
        unconnected: focus.select { |key| isolated?(key) },
        missing_producers: (nodes - processes).select do |key|
          incoming(key).empty? && !outgoing(key).empty? && !seeds.include?(key)
        end,
        unused_products: focus.select { |key| !incoming(key).empty? && outgoing(key).empty? },
        structural_cycles: components,
        blocked_cycles: components.select { |component| component.all? { |key| unreachable[key] } },
        downstream_counts: focus.to_h { |key| [key, downstream(key).size] }
      ))
    end

    # JSON-friendly audit/coverage contract: preserve typed identities as
    # values, rather than letting JSON stringify array-valued Ruby hash keys.
    def report(seeds: [])
      result = audit(seeds: seeds)
      Crucible.freeze_tree({
        graph: graph_data,
        coverage: coverage,
        audit: result.merge(
          blocked_processes: result[:blocked_processes].map { |key, missing| {id: key, groups: missing} },
          downstream_counts: result[:downstream_counts].map { |key, count| {id: key, count: count} }
        )
      })
    end

    # Graph renderer contract: typed IDs, edge provenance and source attributes.
    # No mutation or graph layout data is persisted in the workspace.
    def graph_data
      Crucible.freeze_tree({
        nodes: nodes.map do |key|
          record = workspace.records.fetch(key)
          {id: key, label: record[:display].is_a?(String) ? record[:display] : key.last.to_s,
           kind: processes.include?(key) ? :process : :entity, focused: focus.include?(key)}
        end,
        edges: edges
      })
    end

    private

    # Explain the same fixed point, without introducing a second solver.
    # Every requirement has an explicit satisfaction flag, including an
    # empty any-of group (impossible) and a satisfied any-of with missing alternatives.
    def progression_explanations(result, seeds)
      available = result[:reachable].to_h { |key| [key, true] }
      nodes.map do |key|
        reached = available.key?(key)
        if processes.include?(key)
          requirements = groups.fetch(key).map do |group|
            present, missing = group[:targets].partition { |target| available.key?(target) }
            group.merge(satisfied: satisfied?(group, available), available: present, missing: missing)
          end
          {id: key, kind: :process, state: reached ? :reachable : :blocked, requirements: requirements}
        else
          producers = incoming(key).filter_map do |edge|
            edge[:source] if OUTPUT_ROLES.include?(edge[:role])
          end.uniq
          state = if seeds.include?(key)
            :seeded
          elsif reached
            :reachable
          elsif !producers.empty?
            :blocked
          elsif isolated?(key)
            :unconnected
          else
            :external_gate
          end
          {id: key, kind: :entity, state: state,
           producers: producers.map { |producer| {id: producer, reachable: available.key?(producer)} }}
        end
      end
    end

    def index_edges(endpoint)
      indexed = nodes.to_h { |key| [key, []] }
      edges.each { |edge| indexed.fetch(edge.fetch(endpoint)) << edge }
      Crucible.freeze_tree(indexed)
    end

    def check_node!(key)
      raise Invalid, "Unknown dependency node #{key.inspect}" unless @outgoing.key?(key)
    end

    def isolated?(key) = incoming(key).empty? && outgoing(key).empty?

    def satisfied?(group, available)
      targets = group.fetch(:targets)
      if group[:match] == :any
        targets.any? { |target| available.key?(target) }
      else
        targets.all? { |target| available.key?(target) }
      end
    end

    def traverse(key, direction)
      check_node!(key)
      visited = {key => true}
      queue = [key]
      result = []
      index = direction == :incoming ? @incoming : @outgoing
      endpoint = direction == :incoming ? :source : :target
      cursor = 0
      while cursor < queue.size
        current = queue[cursor]
        cursor += 1
        index.fetch(current).each do |edge|
          target = edge.fetch(endpoint)
          next if visited[target]
          visited[target] = true
          queue << target
          result << target
        end
      end
      Crucible.freeze_tree(result)
    end
  end
end
