# Entities, collections, places and placements

An entity is an authored, identifiable definition (existing Crucible record). A
collection is a grouping. A location is a game-domain definition representing a
place. A placement is an independently identified record referring to an entity
definition; two placements can refer to one oak definition. Neither places nor
placements require a universal geometry, coordinate system, or runtime ECS.

Relationships support four semantic kinds: reference (default), membership,
containment, and connection. They may target a single definition or an explicit
list of definitions. Monomorphic references retain symbol identities;
polymorphic references use [definition, identity] pairs. All references are
validated transactionally. Containment is acyclic but is not necessarily
exclusive ownership; multiple parents are permitted. Travel connections are
directed and may contain cycles. No automatic reciprocal edge is implied.
Collections preserve member order; repeated members are currently permitted.

```ruby
definition :placement do
  relationship :entity, target: %i[monster resource npc]
end

definition :location do
  property :display, :string
  relationship :contents, target: %i[location placement],
               many: true, kind: :containment
  relationship :routes, target: :location, many: true, kind: :connection
end
```

All named target definitions must be declared in the domain. Workspace edges_from,
references_to and reachable_from enable generic graph and tree projections.
The Fairlanes and Rovlem templates expose nested locations, available content
membership, and directed routes. Availability is intentionally a reference to
reusable definitions, not a claim that a concrete runtime instance exists.

Future slices: weighted spawn/availability pools, spatial placement properties,
quantity and capacity, exclusive ownership constraints, route cost and gates
as edge records, scoped modifiers, and generic visual tree/graph affordances.
No game-specific location editor is required. No simulation or visual map is
implemented here. Regression specs are written but not yet executed.
