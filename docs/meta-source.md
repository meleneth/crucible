# Authored workspace contracts

A project revision now contains meta-DSL bytes and their SHA-256 digest,
project DSL bytes and their SHA-256 digest, and starting-resource identities.
There is no writable copy of the compiled schema or graph in PostgreSQL.
The project template only selects initial source; subsequent edits use the
revision's authored contract.

The Meta-DSL tab and project DSL tab share a draft transaction. A save
validates both documents against each other, then atomically appends a
revision using the existing expected-head UUID lock. A contract-only edit
creates a revision even if project source is unchanged. Invalid drafts keep
the last valid projection; no implicit migration or rewriting occurs.
To introduce a required field, edit both documents before saving.
Historical restores and meta-DSL exports include the exact saved contract.

The same restricted Prism compiler runs in native Ruby and Ruby WASM.
It interprets only receiverless, explicitly allowlisted declaration methods,
literal arrays/maps/scalars, and parameterless declaration blocks.
There is no eval of authored source. Unknown methods, receiver calls,
interpolations, splats and assignments are invalid.

## Example

    domain :workshop do
      semantic_type :positive_count, base: :integer, minimum: 1
      definition :part do
        property :display, :string
      end
      definition :assembly do
        property :display, :string
        relationship :inputs, target: :part, many: true, required: false,
          semantic: :consumes, attributes: {quantity: :positive_count}
      end
      projection :manufacturing do
        processes :assembly
        focus :part
      end
    end

    workbench :workshop do
      view :design, projection: :manufacturing do
        dependency_graph
        content_inspector
        coverage_matrix
        audit_panel
        synchronize_selection
      end
    end

Optional vocabulary, grammar and affordances sections use the restricted
forms of the existing trusted builders.

## Independent classification catalogs

Declare as many named catalogs as the model needs. Every catalog has an
implicit required string `display` field and can declare additional typed
scalar metadata. A classification is a typed reference to one such catalog;
its identity is a symbol, not an ordinal or arbitrary text.

    domain :workshop do
      semantic_type :rank, base: :integer, minimum: 1
      catalog :material do
        property :rank, :rank
      end
      catalog :form do
      end
      catalog :habitat do
      end
      definition :item do
        property :display, :string
        classification :material, catalog: :material, required: false
        classification :form, catalog: :form
      end
      definition :fish do
        property :display, :string
        classification :habitat, catalog: :habitat
      end
    end

Project data declares entries independently of their use:

    material :iron do
      display "Iron"
      rank 2
    end
    form :ore do
      display "Ore"
    end
    item :iron_ore do
      display "Iron ore"
      material :iron
      form :ore
    end

Definitions can reference any number of independent catalogs. The
Classifications tab derives a searchable, sortable table and a single selected-entry editor from the catalog's metadata and
record editors provide scoped dropdowns. Required references must exist;
optional references can be absent. Renaming an entry rewrites project data
references in one source transaction; deleting a referenced entry is rejected.
Explicit matrix selectors in the Meta-DSL are separate authored rules;
renaming their entry requires updating those rules, and unresolved selectors
are flagged in the matrix. Catalog entries are not automatically generated
from usages. Numeric rank is metadata rather than identity.

Rovlem, Fairlanes design lab and custom domain are starter options. The
Fairlanes template is a design fixture, not a native runtime or DSL adapter.

## Current boundaries

The browser shell supports up to eight named dependency views with any subset
of the four current panel kinds (one panel per kind per view). Analysis cards
are ordered and titled by the compiled view. Switching views and selecting
records are local operations; graph and coverage selections are independent
unless synchronize_selection is declared. The source-authoring inspector
remains accessible in every view. Starting resources are shared project
context and each view reports ignored resources.
Required and optional single/collection relationships can be supplied during
record creation, with typed target selectors and edge attribute controls.
Optional fields can be inserted or removed where their declaration has
unambiguous standalone source lines. Meta-DSL text and structured AST authoring are implemented; migration generation remains open. Source and record size limits still apply.

The pre-contract schema is intentionally not backward-compatible. The
migration requires an empty project_revisions table; reset the disposable
development database if it has old experimental projects (do not reset a
database that contains work you want to keep). No database reset is run by
this change. Rebuild the backend and WASM assets together after migration.

Run the core and chart gem suites, Rails request/model suites, Node tests,
and the packaged native/WASM parity smoke before deploying.


## Self-describing authoring language

The Meta-DSL editor is bootstrapped through ordinary Crucible authored data.
`Crucible::MetaLanguage::CONTRACT_SOURCE` defines the language-design domain
(contexts, declarations and argument slots), and
`DESCRIPTION_SOURCE` is its project DSL. The generic structured editor
projects that validated workspace into declaration menus and argument forms.
A "Meta-language design" starter opens the same domain and dataset in
Crucible itself for inspection and experimentation.

The trusted compiler kernel still owns the closed dispatch whitelist.
The language projection checks its context/token/child-scope declarations
against that kernel. A project cannot change the compiler's trusted methods
by editing its own meta-DSL; promoting changes to the bootstrap language
requires a reviewed code change.

MetaDocument is the shared restricted Prism syntax editor. Its tree nodes
contain revision-local paths, literal arguments, keyword arguments and
children. Insert, replace and remove operations require the matching source
digest, patch source bytes, then reparse. Header replacements are deliberately
conservative around multi-line headers and comments. Insertion and removal
require standalone declaration boundaries. Raw source remains available
for ambiguous layouts.

The editor's draft transport is pure: the Ruby WASM worker runs the same
MetaDocument operations as the Rails POST /projects/:id/meta_draft fallback.
An intermediate structurally valid draft may fail semantic compilation,
allowing multiple related declarations to be changed before a workspace
save. Neither inspection nor an AST transform appends a project revision.
The existing full contract + project source save validates and persists
both documents atomically. No new persistence tables are needed.

Current editor primitives support symbols, boolean choices, numeric
literals, general Ruby literals, maps, variadic arguments and optional
keywords, cross-reference-aware choice providers and nested map/list editors. The structured tree is limited to
1024 declarations within the existing meta-source byte limit.

### Editor choice providers and literal shapes

The meta-language dataset also defines `choice` and `choice_provider`
records. Argument records reference these providers; the client does not
switch on knowledge of particular game concepts or declaration names.
Providers combine literal choices with the identities of selected
declarations in the current draft. A paired `binding_scope` and
`source_scope` restrict choices by the identity of an enclosing
declaration (for example, a grammar declaration and its record definition).

Choices are advisory: a custom literal remains available while designing
an incomplete contract. The compiler still owns semantic validation.
The same revision-local AST projection includes recursive list/map/literal
shapes for structural editing, and the browser submits literal source
through the existing Prism validation path. No Ruby expressions are evaluated
in the browser or during structured edits.

### Authored editor composition

The language-design domain defines `editor_surface` and `editor_component`.
A surface has one root layout; each component supplies its parent, sibling
position, primitive widget, binding, visibility condition, and optional
command and display text. Forms and pickers bind to the selected declaration
or its child context; actions bind to the current draft or selection.

For example, in the language-design project's DSL:

    editor_component :meta_inspect do
      surface :meta_editor
      parent :meta_root
      position 0
      widget :action
      binding :draft
      visible :always
      command :inspect
      display "Inspect current draft"
    end

`EditorComposition` compiles these ordinary records into a frozen component
tree (bounded depth and count, unique sibling positions, no cycles or
cross-surface parents). A closed primitive/binding/command ABI prevents
arbitrary handlers. Removal actions require confirmation. The browser renders
the projected tree using the existing RetroUI widget templates and resolves
bindings against the current revision-local selection. It never evaluates
authored expressions or lets a submitted form override its command or path.

In the Meta-language design starter, changing these records updates the
Meta-DSL tab's layout on valid draft preview, and saving persists the design
as ordinary project DSL. Invalid compositions fail validation. This is a
local preview of the authored surface, not a global replacement of the
trusted bootstrap language. The bootstrap grammar/slot catalog and AST
operations remain unchanged until a reviewed promotion. The next section describes the separate project surface primitive ABI.

## Project-specific design surfaces

A workbench view may declare a single `surface` block. The nested syntax is
compiled to the same component-record IR as the Meta-language design lab,
with project-specific primitives and checked bindings. The Design tab renders
the selected view's surface; the standard Records, Analysis and source tabs
remain available for navigation and recovery.

    workbench :workshop do
      view :manufacturing, projection: :manufacturing do
        synchronize_selection
        surface do
          layout :workshop, binding: :columns do
            component :parts, widget: :record_list, binding: :records,
              command: :select, definition: :part, display: "Parts"
            layout :details do
              component :fields, widget: :record_properties, binding: :record,
                command: :edit_properties
              component :links, widget: :record_relationships, binding: :record,
                command: :edit_relationships
              component :graph, widget: :dependency_graph, binding: :graph,
                command: :select
            end
          end
        end
      end
    end

Layout identities and component identities are unique within a surface.
Sibling order is the order of the declarations. Layout bindings are
`stack`, `columns`, `detail` and `tabs`. A tabs layout mounts only its active visible child and uses the child display labels (or identities) as navigation; tabs can be nested and selection survives projection updates. Visibility is `always`, `selected`,
`current` (the projection matches the draft) or `stale`. Each component may
supply a display label. Record widgets optionally filter to a declared
definition. Catalog definitions are managed through the classification catalog editor.

| Widget | Binding | Command |
| --- | --- | --- |
| record_list | records | select |
| record_create | definitions | create |
| record_inspector | record | edit_record |
| record_properties | record | edit_properties |
| record_relationships | record | edit_relationships |
| record_progression | record | — |
| dependency_graph | graph | select |
| coverage_matrix | coverage | select |
| audit_panel | audit | — |
| starting_resources | seeds | change_seeds |
| catalog_editor | catalogs | edit_catalogs |
| classification_matrix | query | — |
| message | none | — |

Analytical components automatically request their corresponding projection
panels; explicit panel declarations are optional when a surface is present.
The project primitive ABI is separate from the Meta-DSL syntax editor ABI:
for example, a project record list cannot bind to a meta-source edit command.
The existing AST operations, local selections, revision locking and draft
validation still apply. A valid surface edit reprojects locally and saves as
part of the normal Meta-DSL revision, without a new persistence model.

The Rovlem, Fairlanes, custom and language-design starters include example
surfaces. The language-design dataset now also describes the surface grammar
and choice providers, making new layouts editable through the structured
Meta-DSL editor. The bounded preview record limit is 256 for project data and 512 for the
bootstrapped language dataset.

## Named queries and derived bindings

A view may declare named queries over one record definition or over another
query in the same view. All results are computed by the shared Ruby projection
engine against the same immutable workspace revision and seed-sensitive
dependency report. There is no JavaScript predicate evaluator, SQL, or authored
Ruby execution.

    query :materials, from: :item do
      calculate :tier_rank, [:catalog, :tier, :rank]
      calculate :tier_label, [:catalog, :tier, :display]
      where :tier_rank, :gte, 2
      column :tier_label
      column :category
      metric :progression_state, label: "Acquisition"
      order_by :tier_rank
      group_by :category
    end

    query :missing_sources, based_on: :materials do
      audit :missing_producers
      metric :downstream, label: "Downstream records"
      order_by :downstream, metric: true, direction: :desc
    end

    surface do
      layout :report, binding: :columns do
        component :missing, widget: :query_table, binding: :query,
          query: :missing_sources, command: :select
        component :total, widget: :query_count, binding: :query,
          query: :missing_sources
        component :categories, widget: :query_groups, binding: :query,
          query: :materials
      end
    end

- Exactly one of `from` (record definition) or `based_on` (query identity).
  A derived query starts from the parent's matching identities; it declares
  its own columns, grouping and ordering. Forward references are allowed;
  unknown references and cycles are rejected.
- `where field, operator, value` filters typed properties. Operators:
  `eq`, `ne`, `lt`, `lte`, `gt`, `gte`, `contains` (strings only),
  `present`, `missing` (no value). Missing values do not satisfy comparisons,
  including inequality. Predicates and audit clauses are combined with AND.
  Thresholds are checked against the property's base type, not its value bounds.
- `where_metric`, `metric` and `order_by ..., metric: true` use typed
  analytical fields: incoming/outgoing/upstream/downstream counts,
  unconnected peer count, progression state, blocked requirement-group count
  (processes), and producer count (entities). Metrics outside their applicable
  projection or record kind are absent, not zero.
- `audit` filters by membership in reachable, unreachable, missing_producers,
  unused_products, unconnected, blocked_processes, or blocked_cycles.
- `column` and `metric` project ordered typed columns with optional labels.
  Rows always carry their original typed identity; ordering ties are resolved
  by identity and missing values sort last, even descending.
- `group_by` groups one property and produces counts; absent values are a
  separate group. Query counts, groups and ordered rows are calculated in Ruby.
  A query-bound record_list also respects the projected row order.
- Query widgets select ordinary records using their typed identities and share
  the existing selection and editing paths. A query cannot mutate records.
  Query names are scoped to a view; a groups widget requires a grouped query.

The structured Meta-DSL editor derives field suggestions from a query's source
definition, following based_on references inside the same view. Its named
query dropdown is also view-scoped. Ruby validates the actual type, operator,
metric, and binding compatibility.

The Rovlem Design surface demonstrates a material catalog, acquisition state,
category counts, missing source priorities, and blocked production actions.
Carbn invalidates the custom surface independently when its query outputs or
layout change; an unchanged source-only comment does not refresh it.
Queries are bounded to 32 per view and 16 predicates, audit terms, columns and
sort keys per query. The general source and record limits still apply; the
self-describing language-design lab has a separate 512-record bound because
its expanded bootstrap dataset contains 372 records.

## Typed calculations and aggregates

Queries can declare virtual scalar fields without changing any project records:

    query :recipe_economics, from: :action do
      calculate :input_cost, [:sum, [:related, :inputs, [:multiply, [:edge, :quantity], [:field, :unit_value]]]]
      calculate :output_value, [:sum, [:related, :outputs, [:multiply, [:edge, :quantity], [:field, :unit_value]]]]
      calculate :net_value, [:subtract, [:calc, :output_value], [:calc, :input_cost]]
      column :input_cost
      column :net_value
      order_by :net_value, direction: :desc
      aggregate :average_net, :mean, :net_value
      aggregate :known_costs, :count_present, :input_cost
    end

Expressions are literal trees compiled against the domain. `field` reads a
property of the current record; `related` traverses an authored relationship
and evaluates its child expression at each target; `edge` reads attributes
on that relationship member. Nested traversals are explicit and finite; all
polymorphic target branches must agree on compatible scalar types.
`metric` references the existing dependency analysis and `calc` references
another calculated field of the query root. Calculations may forward-reference
each other but not form cycles or shadow properties. Derived queries inherit
calculations (not aggregates). Calculations can be used in predicates, columns,
ordering, grouping and aggregates.

Arithmetic operators are `add`, `subtract`, `multiply` and `divide`;
`coalesce` explicitly supplies a fallback for an unknown scalar. Collection
reducers are `sum`, `product`, `mean`, `minimum`, `maximum`, `count`
and `count_present`. A numeric reduction with an unknown member is unknown,
rather than silently dropping it. Empty sums/products are 0/1 respectively;
other empty numeric reductions are unknown. Division by zero and out-of-range
numeric results are unknown. Numeric calculations are bounded to the portable
safe magnitude 2^53-1. An expression has at most 128 compiled nodes, depth 12,
and evaluation is bounded to one million steps per query evaluation pass.

An aggregate projects a labeled typed total over the matching rows; if the
query groups rows, the same aggregate is projected for each group. The
`query_summary` widget renders aggregate totals; `query_groups` renders group
counts and aggregates. The Meta-DSL language dataset describes both new
declarations and the expression-operator choices; the structured literal
editor can edit nested expressions without executing authored code.

Rovlem's starter includes illustrative prices and recipe durations, with
input cost, output value, net value and production units per minute. These
are analytical estimates from the authored data, not a recursive acquisition
cost model or a time-based economic simulation.

## Scenario comparisons

A view can declare typed experimental inputs and named alternatives. These are
part of the persisted Meta-DSL, not extra project records or mutable runtime
globals.

    parameter :speed, :decimal, default: 1.0, minimum: 0.001
    parameter :ingredient_cost, :decimal, default: 1.0, minimum: 0
    scenario :faster_production, values: {speed: 1.5}
    scenario :scarce_ingredients, values: {ingredient_cost: 1.5}

    query :production_balance, based_on: :recipe_economics do
      calculate :adjusted_rate, [:multiply, [:calc, :units_per_minute], [:param, :speed]]
      calculate :adjusted_net, [:subtract, [:calc, :output_value], [:multiply, [:calc, :input_cost], [:param, :ingredient_cost]]]
      aggregate :mean_rate, :mean, :adjusted_rate
      aggregate :mean_net, :mean, :adjusted_net
      compare_scenarios
    end

    surface do
      layout :balance do
        component :comparison, widget: :query_compare, binding: :query,
          query: :production_balance
      end
    end

- Parameters are scoped to their view, use domain scalar types and have
  required defaults. Optional numeric bounds further restrict a parameter.
  Defaults and every alternative override are validated when compiling the
  Meta-DSL. Unknown parameter names, duplicate identities, invalid types and
  out-of-range values are rejected.
- The implicit baseline is the complete default parameter map. Each
  alternative independently overlays that map; alternatives do not inherit
  values from previous runs. Scenario names are local to a view and
  `baseline` is reserved.
- `[:param, :name]` reads a validated value at either root or relationship
  scope. The parameter's static base type participates in expression typing.
- Standard query output always represents the baseline. An opted-in query
  additionally projects ordered scenario IDs, effective parameter maps,
  matching row counts and aggregate totals. Alternative runs re-evaluate the
  query and its ancestors, so derived filters and calculated fields can
  change result membership. They do not mutate records, graph edges, seeds or
  dependency reports.
- The query comparison widget shows the effective inputs, matching row count
  and aggregate totals. A comparison requires at least one alternative.
  Unknown totals are rendered as not supplied, not zero.
- Each view is bounded to 16 parameters and six alternatives plus baseline.
  Each run has the existing expression evaluation budget; alternatives
  evaluate only the requested comparison queries and their ancestors.

The self-describing language dataset includes the parameter and scenario
declarations, comparison flag, expression operator, and query comparison
widget. Editing parameters uses the existing structured Meta-DSL editor and
project revision persistence path. The current comparison output is
aggregate-level rather than a per-record diff, and uses explicitly named
alternatives rather than automatic parameter sweeps.

## Recursive production plans

A view can declare an immutable production request and compose its projected
result into a design surface:

    plan :iron_batch, target: [:item, :iron], quantity: 100 do
      recipe [:item, :ore], using: [:action, :mine]
      external [:item, :coal]
    end

    surface do
      layout :production do
        component :plan, widget: :production_plan, binding: :plan,
          plan: :iron_batch
      end
    end

The target is a typed focus identity and the request is a positive whole
quantity. Production uses the view's existing dependency graph and reads
the `quantity` edge attribute, `duration_seconds` process property and
`unit_value` external resource property by
default; override these schema names using `quantity_attribute:` and
`duration_field:` and `value_field:`. Quantitative consumption/cost and production require
explicit positive whole edge quantities. No implicit quantity of one is
assumed. Missing or invalid quantities stop expansion with a diagnostic.

The planner recursively satisfies demand in deterministic typed identity
order. It consumes available surplus first, rounds required recipe batches
up, expands input demand, then records the produced items and byproducts.
Output surplus is retained for subsequent demands in that plan only.
Resources without a producer are external supply requirements, not free
items. External supply quantities are multiplied by authored unit values;
the total is unknown if any required external value is absent. Internal
production does not imply labor, energy or gate acquisition charges. An explicit `external` declaration can force external acquisition
even when producers exist. A resource with several producers requires an
explicit `recipe` choice; incompatible choices, cycles, missing records
and quantitative alternative input groups produce diagnostic results rather
than silently choosing a route. Missing target records are permitted in
an empty or partially populated project draft.

Prerequisite and capability groups remain distinct, with their authored
all/any semantics and current seed-sensitive structural reachability.
They are not consumed and are not a guarantee of inventory availability
or of executable timing. The projected duration is the sum of sequential
recipe batch times, not elapsed wall-clock time; it excludes external
acquisition time and gate unlocking time. Missing durations or incomplete
expansion leave this total unknown. Partial steps and requirements are
explicitly marked incomplete when expansion stops.

The planner is bounded to eight requests per view, 64 overrides per request,
48 recursive resource levels, 4096 demand expansions and one billion units
per quantity. It is a deterministic, discrete bill-of-materials expansion,
not an optimizer, scheduler, inventory simulation or automatic gate
acquisition planner. It does not assume concurrent processing or solve for
an optimal combination of recipes. Sibling demand order is deterministic
and may result in non-optimal surplus or external procurement.

The Meta-DSL describes the plan declarations, scoped plan choices and
production plan widget. Plan definitions persist through the ordinary
revision path; the derived results are recomputed in Rails and WASM.

## Production pacing and bottleneck audit

Production planning additionally projects a separate, conservative timing
model. Timing is derived from the expanded plan; it does not change material
requirements, recipe choices, or sequential batch work.

    definition :item do
      property :acquisition_seconds, :decimal, minimum: 0, required: false
      # Other item properties and relationships omitted.
    end

    definition :action do
      property :duration_seconds, :decimal, minimum: 0.001, required: false
      property :parallel_batches, :integer, minimum: 1, maximum: 10000, required: false
      # Other action properties and relationships omitted.
    end

    plan :iron_batch, target: [:item, :iron], quantity: 100,
      acquisition_field: :acquisition_seconds, capacity_field: :parallel_batches do
    end

    surface do
      layout :production do
        component :pacing, widget: :production_pacing, binding: :plan,
          plan: :iron_batch
      end
    end

- Procurement time is quantity × authored seconds per externally acquired
  unit. Zero is a valid explicit instantaneous procurement assumption.
  Missing/invalid acquisition times remain unknown.
- Each production step follows the expansion order. Its batches run in waves
  of the authored parallel capacity; waves = ceil(batches / capacity).
  Capacity defaults to one when omitted. Invalid explicit capacities are
  unknown. Duration per wave is the existing authored batch duration.
- Production elapsed time is the sum of wave durations. It is distinct from
  the original plan's full sequential batch work. The modeled total adds
  serial procurement and production elapsed time. A missing component leaves
  the total unknown rather than contributing zero. Unresolved expansions
  suppress their totals. Target units per hour is computed only for known,
  positive modeled time.
- Bottlenecks are ranked by duration contribution under this model. Multiple
  stages of one process are grouped; external resources remain distinct.
  Unknown durations sort last and prevent shares from being calculated.
- Gate state is the existing seed-sensitive structural audit, separate from
  the time estimate. Even a known duration is conditional when gates are
  blocked. Unlocking, queue contention, transport, and concurrent execution
  of different stages are not modeled. The result is an estimate under these
  explicit assumptions, not an optimal schedule or sustainable throughput.

Rovlem includes illustrative resource acquisition rates and two parallel
smelting lanes. For 100 bars the fixture has 800 procurement seconds, 600
sequential batch-work seconds, 300 production elapsed seconds, and 1100
modeled seconds before gate unlocking. Its top timing contribution is ore
acquisition. Both field bindings and the new widget are described by the
bootstrapped Meta-DSL.

## Parameter sweeps and sensitivity

A view can define an ordered, one-parameter experiment using the same
validated scenario parameters and immutable workspace as named comparisons.
The other parameters remain fixed at an explicitly authored reference:

    parameter :speed, :decimal, default: 1.0, minimum: 0.001
    parameter :ingredient_cost, :decimal, default: 1.0, minimum: 0
    scenario :accelerated, values: {speed: 1.5}
    sweep :cost_curve, parameter: :ingredient_cost,
      values: [0.5, 1.0, 1.25, 1.5, 2.0], based_on: :accelerated

    query :balance, based_on: :recipe_economics do
      calculate :adjusted_net, [:subtract, [:calc, :output_value], [:multiply, [:calc, :input_cost], [:param, :ingredient_cost]]]
      aggregate :net, :mean, :adjusted_net
      compare_sweep :cost_curve
    end

    surface do
      layout :analysis do
        component :sensitivity, widget: :query_sweep, binding: :query,
          query: :balance
      end
    end

- The sweep parameter must resolve to a numeric scalar type. All points
  must satisfy its type and bounds, be explicit literals, and increase
  strictly. The reference defaults to the baseline but may name any
  alternative in the view, even one declared later.
- Each sample overlays exactly one value on the reference scenario.
  The reference itself need not occur in the list of sampled values.
- `compare_sweep` can be repeated for several named sweeps on one query.
  The query and its ancestors rerun for every requested parameter assignment,
  including inherited predicates. Query results without this opt-in do not
  carry sweep projections; normal result rows still represent the baseline.
- All identical parameter maps share one evaluation pass across named
  comparisons and sweeps. Graph metrics and audit sets are reused because
  experiments do not mutate the graph or seeds. Alternative row sets are
  discarded after retaining their counts and aggregate summaries.
- A sweep includes the reference parameters and outputs, point values,
  matching row counts and aggregate outputs. For each metric it also projects
  absolute delta from the reference and a secant slope relative to the
  immediately preceding sample (output difference divided by parameter
  difference). First-point slopes, unknown endpoints and out-of-range
  arithmetic yield unknown values. No interpolation or derivative is assumed.
- A view supports four sweeps, two to twelve points per sweep, and at most
  24 authored points across them in total. The existing per-evaluation
  expression budget still applies.
- The `query_sweep` widget displays a result matrix and lets the designer
  inspect one metric's delta and slope. Scoped parameter, scenario and sweep
  choices are described by the self-hosted language dataset. Sweep definitions
  persist through the normal Meta-DSL revision path.

The initial facility isolates one variable at a time; it is not a Cartesian
parameter-grid search, multivariable optimizer, or a modification to the
production scheduler. It can evaluate nonlinear or discontinuous effects
expressible through existing typed queries, including changing filter
membership. Production-plan parameter bindings are a separate future layer.


## Classification coverage matrices

A named query may audit combinations across two independent catalog-backed
fields. The axes default to all declared entries, or may specify ordered
`row_values` and `column_values` subsets. Expected and excluded cells are
explicit design intent, not inferred from existing records.

    query :family_coverage, from: :item do
      matrix :material, :category, column_values: [:ore, :bar, :weapon, :armor]
      expect_cells :iron, [:ore, :bar, :weapon, :armor]
      expect_cells :copper, [:ore, :bar, :weapon, :armor]
      expect_cells :tin, [:ore, :bar]
      exclude_cells :tin, [:weapon, :armor]
    end

    component :families, widget: :classification_matrix, binding: :query,
      query: :family_coverage

The engine projects present/missing expected combinations, excluded (N/A)
or unexpected combinations, and unspecified/unplanned combinations. It
includes record identities and counts for each cell, counts for incompletely
classified and out-of-scope records, and unresolved-rule diagnostics.
Axes are limited to 64 entries each, and authored rules to 1024 cells.
This is an audit tool, not an automatic record-template generator.
