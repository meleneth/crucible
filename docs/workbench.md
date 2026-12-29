# Workbench contracts and compact member transactions

The presentation DSL is trusted definition code. It refers to a domain and
named semantic projections, not a particular project source, and owns neither
project content nor selection state.

    domain = Crucible::Labs.rovlem_progression
    grammar = Crucible::Labs.rovlem_progression_grammar(domain)
    doc = Crucible::Source.new(domain, Crucible::Labs.rovlem_compact_source, grammar: grammar)

    bench = Crucible.workbench(:material_progression, domain: domain) do
      view :materials, projection: :production do
        dependency_graph
        content_inspector
        coverage_matrix
        audit_panel
        synchronize_selection
      end
    end

Views and panels have unique names within their scopes. Panels may be named
explicitly (dependency_graph :graph, for example). View projection IDs are
validated against the domain at compilation. The workbench accepts an optional
Affordances registry and resolves field capabilities at build time, freezing
them into the presentation contract; mutating a registry later does not change
an existing workbench.

    snapshot = bench.snapshot(doc,
      selections: {materials: [:item, :iron]},
      seeds: {materials: [[:item, :ore], [:item, :coal], [:milestone, :smithing_20], [:milestone, :forge]]})

A snapshot is a frozen, data-only structure over one source revision. It
includes graph data, coverage rows, structural audit data, and an inspector
with selected record fields, descriptors, resolved affordances and transitive
navigation. The selection ID is a typed record key, not a graph layout
identifier. Shared-selection panels specify the same view selection_key.
Selection and seed state are supplied by the consumer; the workbench does not
persist them. Views without shared selection can still inspect a supplied
node. Unknown selections and view state are rejected. JSON serialization
preserves typed identity arrays.

The core workbench remains headless. The optional inspector catalog supports
local selection without extra projection calls. The initial Rails/Stimulus
consumer is documented in [browser workbench](browser-workbench.md).
Consumers can pass graph panel data to Crucible::Charts.graph. The snapshot
does not contain executable presentation code or a second copy of writable
project content.

## Structural compact source edits

For a many-valued relationship with a compact entry grammar, use:

    updated = doc.edit_members([:action, :smelt], :inputs,
      members: [
        1,
        {insert: {target: :ore, attributes: {quantity: 4}}}
      ],
      expected_revision: doc.revision)

The member sequence uses original revision-local indices and explicit new
canonical values. Each existing index may appear at most once; omitted
indices are removed. Insertion uses the single matching grammar token by
default, or an explicitly supplied token in the insertion hash if several
tokens map to the same field. Attributes must be representable by the
selected token. The entire candidate is reparsed and validated, and the
original remains immutable. Persist the result using an external revision
compare-and-swap as with ordinary Source edits.

Existing compact calls own their full statement line(s), indentation,
trailing inline comment and newline. Reordered existing calls retain their
exact bytes; unrelated statements and standalone comments stay in their
original slots. Insertions inherit the first slot's indentation and newline
convention. Added overflow members occupy the final slot. Removed member
lines (including inline comments owned by the member) are deleted. Shared
lines or ambiguous trivia are refused rather than reformatted.

Removing the last member explicitly writes the canonical field with an empty
array, preserving the distinction between a missing optional requirement and
an empty any-of requirement. The empty literal can be replaced by new compact
calls. An absent field can also receive compact calls immediately before a
standalone closing end of a multiline declaration. Nonempty canonical arrays
continue to use ordinary Source#edit rather than this API.

edit_members addresses one relationship in one source transaction. Combining
multiple compact structural operations across fields/declarations, grammar for
nested requirement groups, and trivia-aware editing of canonical collection
members remain separate future work. Recompute the workbench after each
successful source edit; neither graph nor panel data is an editing store.

### Navigation-first editor surfaces

Use a navigation layout when the authored sections are independent browsing or
editing destinations, rather than simultaneous dashboards:

```ruby
layout :workspace, binding: :navigation, display: "Browse sections" do
  layout :monsters, binding: :columns, display: "Monsters" do
    component :monster_list, widget: :record_list, binding: :records,
      command: :select, definition: :monster, display: "Monster declarations"
    component :monster_fields, widget: :record_properties, binding: :record,
      command: :edit_properties, definition: :monster, display: "Fields"
  end
  component :balance, widget: :query_table, binding: :query,
    query: :monster_balance, command: :select, display: "Balance"
end
```

The labels and order come from the contract. No child is mounted until chosen;
the active section survives projection refreshes. Clicking a record link opens
its uniquely matched typed record browser when available. Unlike a tab layout,
navigation starts at a list of destinations rather than auto-opening the first.

Record-property browsers show labeled values first. Selecting a field mounts
only its editor; Back to list returns to the field overview. Native collections
use the same primitive at every nested level, retaining the original source
paths. Source-only fields remain read-only. Specialized formula/graph views are
available on the corresponding field. Set/Apply still writes through the existing
validated revision operation; navigating away from an unsubmitted form does
not save it.

The shipped native starters use navigation. The additive upgrade revises only
byte-identical prior shipped Meta-DSLs; customized contracts and previous
revisions are not rewritten.
