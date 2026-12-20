# Dependency projections and progression audits

Dependency views are schema declarations over an immutable Workspace, not
separately authored trees. The original relationship kind (reference,
membership, containment, connection) is independent of dependency semantics.

    definition :recipe do
      relationship :ingredients, target: :item, many: true,
        semantic: :consumes, attributes: {quantity: :positive_count}
      relationship :products, target: :item, many: true,
        semantic: :produces, attributes: {quantity: :positive_count}
      relationship :tools, target: :milestone, many: true,
        semantic: :capability, match: :any, required: false
    end
    dependency_view :production, processes: :recipe, focus: :item,
      adjacent_by: %i[category tier]

All named definitions, roles and adjacency properties are validated when the
domain is compiled. Existing declarations need no migration. The view selects
process definitions, focus definitions, roles (all by default) and optional
same-definition peer properties. These let an author define multiple
overlapping projections over the same source. Untagged relationships do not
become inferred dependencies. Tagged relationships on definitions not included
as processes are not part of the view.

Input roles consumes, requires, cost and capability point from target to
process; output roles produces and unlocks point from process to target.
Attributes and source addresses survive projection. Output relationships
cannot directly grant another process; use a capability/milestone instead.
Every input field is a group, AND across fields, with match: :all or
match: :any within each many-valued group. Omitting an optional input field
imposes no requirement; explicit empty all is satisfied and empty any is not.
Alternative producers are independent processes. Nested arbitrary boolean
expressions and level thresholds are not yet modeled; represent milestones
explicitly. Views with a subset of roles analyze only that subset.

    require "crucible"
    require "crucible/source"
    domain = Crucible::Labs.rovlem_progression
    doc = Crucible::Source.new(domain, Crucible::Labs.rovlem_progression_source)
    graph = doc.workspace.dependency_graph(:production)
    graph.upstream([:item, :iron])
    graph.downstream([:item, :iron])
    graph.unconnected_peers([:item, :iron])
    graph.coverage
    seeds = [[:milestone, :smithing_20], [:milestone, :forge]]
    graph.audit(seeds: seeds)

Focus records remain visible even when they have no edges. Peers share
definition and all specified property values; absent properties do not match.
With no adjacency properties, all records of the same focus definition are
peers. Unconnected peers have no dependency edges in this view; related peers
are not dependency edges themselves. Coverage includes direct degrees and
transitive upstream/downstream counts.

Reachability is a monotone fixed-point over explicit starting entities and
processes with satisfied input groups; processes without requirements are
available by default. It abstracts away inventory counts, resource depletion,
skill experience, duration, stochastic outcomes and scheduling. It detects
structural accessibility, not whether a particular inventory is sufficient.
Starting entities must be known graph nodes; processes cannot be seeded.
Quantities remain provenance for a future quantitative analysis.

Audits return unconnected focus records, missing producers (unseeded referenced
input entities without a producer; this may be an intended external gate),
unused products, reachable and unreachable nodes, unsatisfied process groups,
structural strongly connected components with cycles and fully blocked
cyclic components. A cycle is not itself an error. Downstream counts are
structural impact, not proof of mandatory bottlenecks. All audit findings are
candidates for designer review, not universal validation errors.

## Authoring and charts

    report = doc.dependency_report(:production, seeds: seeds)
    edge = graph.incoming([:action, :smelt]).find { |e| e[:role] == :consumes }
    updated = doc.edit({edge[:address] + [:attributes, :quantity] => 4},
                       expected_revision: report[:revision])
    updated.dependency_report(:production, seeds: seeds)

Edge addresses resolve within the original Source revision, including array
indices for repeated references. Use the existing Source transaction contract,
not mutations of graph data. Reproject after an edit. Reports convert maps
keyed by typed identities to rows for JSON transport. The graph_data projection
retains parallel edges and isolated nodes.

With the independent crucible-charts gem:

    require "crucible/charts"
    spec = Crucible::Charts.graph(:production, **graph.graph_data)
    JSON.generate(spec)

The chart compiler validates normalized node identities, endpoint references,
and JSON-safe metadata. It emits a directed versioned graph spec; it does not
implement D3 layout, gestures, graph editing UI or Rails routes. Existing
line/scatter/histogram chart contracts are unchanged.

The Rovlem companion fixture is synthetic and intentionally exposes dead ends,
unconnected peers, external requirements and a blocked resource cycle. It
does not replace the existing Rovlem lab or reproduce a shipped game. The
new regression suites must be run in the user's Ruby/Docker environment.

## Inspecting why progression is blocked

The audit includes a `progression` row per projected typed identity. Process
rows contain every input group with its original match policy, full targets,
available and missing targets, and a satisfaction flag computed from the
same fixed point as reachability. An available alternative is sufficient for
an any-of group even if other alternatives are missing; an explicitly empty
any-of group is blocked. Entity rows distinguish starting resources, reachable
production, blocked producers, unconnected content, and external gates.
Each producer is an alternative acquisition route, not a required dependency.
These explanations do not enumerate minimal seed sets or simulate resource
quantities.

The inspector exposes acquisition and requirement groups, navigable upstream,
downstream and peer identities; the audit expands blocked processes and the
coverage matrix displays transitive counts. All derive from the active
projection and the current validated draft, including in the WASM worker.
A shared starting resource that is a process in another named projection is
ignored in that projection rather than directly enabling a process.
