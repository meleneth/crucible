# Attributed relationships and weighted pools

A relationship may declare typed attributes. Existing unattributed references
retain their original representation. An attributed reference is represented
as a hash containing target and attributes. Polymorphic targets retain the
[definition, identity] pair. Attributes belong to the edge, not the referenced
entity, so the same resource can have different quantities and weights in
different places.

```ruby
relationship :resources, target: :resource, many: true, kind: :membership,
  attributes: {weight: {type: :decimal, minimum: 0},
               quantity: {type: :integer, minimum: 1}}
```

A value for this relationship is an array of entries:
```ruby
[{target: :oak, attributes: {weight: 3, quantity: 2}},
 {target: :ash, attributes: {weight: 1, quantity: 1}}]
```

Workspace validates attributes and references atomically. Graph traversal
still follows target identities. edges_from exposes the attributes for
analysis. WeightedPool.from_edges derives exact probabilities, expected
draws and acquisition chance after independent draws with replacement.
Seeded callers supply their RNG. Zero-weight targets are never sampled;
an all-zero pool is invalid. Repeated targets aggregate weights.

This is a probability primitive, not a complete loot engine: quantity,
conditional drops, pity systems, multiple simultaneous rolls, depletion,
respawn, gates and travel pathfinding are not implemented here. Existing lab
templates are unchanged to avoid changing their record contracts without an
adapter migration. No browser affordance or game runtime adapter is implied.
Regression specs are provided but have not been executed in the connector.
