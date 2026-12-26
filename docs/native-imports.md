# Native DSL design imports

Crucible can now project explicitly selected, existing literals and bounded numeric expressions directly
out of a Ruby DSL which contains ordinary executable Ruby. The entire original
source remains the project DSL, including comments, loops, lambdas, requires,
unmodeled hashes and other declarations. The workbench **never evaluates** it.
This is not a complete semantic import, game compiler, or game validator.

The original source snapshots are pinned to the following upstream revisions:

| Starter | Repository revision | Original file |
| --- | --- | --- |
| Fairlanes — Content and balance | `meleneth/fairlanes@08ec058160401f4510525ca4076eeacef677d332` | `scripts/fairlanes_content_declarations.rb` |
| Fairlanes — Story | same | `scripts/fairlanes_story_declarations.rb` |
| Vectorburn — Level design | `meleneth/vectorburn@0b6201036e45cd029e8ad2b738c4f879b7ae6399` | `levels/intro.rb` |
| Vectorburn — Weapon balance | same | `weapons/special.rb` |
| Abstract Motifs — Organism design | `meleneth/abstract_motifs@c5b76d2b39559a213c3e16e032415c7908c6f7db` | `examples/organism.rb` |

An additive migration creates these projects if their lab is absent; it does not
reset Rovlem or overwrite existing native projects. The same starters appear in
the project creation selector. Existing source export exports the current native
DSL bytes; no automatic upstream commit or synchronization is performed.

## Meta-DSL contract

Each imported source has its own authored Meta-DSL in `lib/crucible/imports`.
For example:

    definition :enemy do
      property :health, :decimal, required: false
      property :speed, :decimal, required: false
    end

    grammar do
      native_record :enemy, form: :block, within: :level,
        receiver: "Vectorburn::Levels"
    end

The native grammar matches immediate calls only in the specified lexical
scope. Default form is `:keywords`, and default identity is the first literal
symbol argument. Other supported identities are `:parent` (parent's first
literal symbol), `:singleton` (the token), and `:ordinal` (source-local call
order; not a stable identity across reorder). All names and receiver paths
are matched as syntax; they do not invoke Ruby methods or resolve constants.

These mappings project existing scalar fields. The new bindings expose nested
collections and specialized views using the same source revision transaction:

    grammar do
      native_record :friendly, within: :weapon, identity: :parent
      native_field :friendly, :damage, view: :formula,
        samples: [{rank: 1, power: 0}, {rank: 2, power: 1}]
    end

## Editor coverage

| Reusable affordance | Actual imported use |
| --- | --- |
| Nested literal tree | Fairlanes recipes, monster skills/resistances, gear, encounter pools, dialogue and routes |
| Weighted distribution | Fairlanes equipment-profile stat, equipment and armor weights |
| Dialogue graph | Fairlanes dialogue nodes, choices, events and external exits |
| Relative cubic path | Vectorburn flight paths, control points, segments and duration |
| Timeline | Vectorburn directly authored encounter/supply calls (seconds) and corridor intervals (world x) |
| Numeric curve | Vectorburn weapon lambdas and Fairlanes stat-only capped scaling |

The Meta-DSL declares `native_field` views and `native_analysis` analyses;
no project names are hard-coded in the UI. Native record mappings can select
a literal receiver and positional argument slots. Every edit is revision
checked and patches a Prism byte range, then parses the entire new document.
Collection leaves can be edited independently. Pure arrays and braced hashes
without comments can also be replaced as a unit (add, remove, reorder).
Computed children remain opaque; comments and arbitrary source are preserved.

Formula previews accept numeric literals, the declared lambda parameters,
arithmetic, comparisons and a conditional; they compile to a closed numeric
interpreter with finite bounded results. No Ruby eval or arbitrary method
dispatch. Sample values validate against the declared property type. Samples
are authored in the Meta-DSL, not assumed to represent every possible runtime
input. Unsupported formula expressions remain opaque. The Fairlanes stat
curve excludes resource and affinity adjustments. Weighted charts show
normalized literal weights, not guaranteed runtime roll probabilities.

Timelines are partial: loops and computed values do not execute, and generated
encounters/defaults are not inferred. Native forms cannot create, remove or
rename top-level declarations or insert missing fields. These remain raw
source operations; run the originating game's compiler/test suite before
promoting source back upstream. Non-native projects retain their closed grammar.

The follow-up migration upgrades only previously shipped, byte-identical
native Meta-DSL contracts by appending a new revision with the original source
and seeds. Custom contracts, incompatible sources and previous revisions
remain untouched.

Fairlanes' generated declarations and Vectorburn HUD DSL remain unimported.
Hyperverse currently has no discovered Ruby game-design DSL: its sector and
drone tuning lives in native C++. Leave its source of truth there until a real
design-data extraction is agreed.

## Abstract Motifs: procedural artwork

The starter uses the upstream standalone organism expression, including the palette, style, motif hierarchy, radial zones, layers and colony. The meta-DSL maps nested immediate lexical scopes (e.g. `within: [:canvas, :motif, :layer]`) and exposes numeric range endpoints and arguments to explicitly named helper calls (e.g. `calls: [:radial]`). The trusted projection never invokes those helpers.

The Dependencies tab suggests the pinned Abstract Motifs Git gem. Build the overlay, review the source URL and load the isolated runtime; then use **Render current DSL** to display the actual SVG returned by the DSL. Edits remain source-preserving and rendering is explicit.
