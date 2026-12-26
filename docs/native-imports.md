# Native DSL design imports

Crucible can now project explicitly selected, existing scalar literals directly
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

These mappings project only declared scalar fields. Existing literal edits
use Prism value byte ranges and the same revision/digest transaction as the
canonical DSL. Forms cannot create, remove or rename native declarations,
or insert missing fields: opaque Ruby may refer to them. Use raw source for
these operations, and run the originating game's compiler/test suite before
promoting source back upstream. Computed and unsupported mapped fields are
identified as opaque in the editor. Defaults and generated rows are not
inferred. Non-native projects retain their existing closed grammar.

## Current editor coverage and next affordances

- Fairlanes content: separate skill, monster, gear, consumable, material,
  recipe, biome, status, equipment policy, scaling and resource pages.
  Literal XP, duration, monster stats, learning chance and budget tuning are
  editable. Tables compare authored values, not generated runtime defaults.
- Fairlanes story: story events, objectives, dialogue headers and the
  opening regression's scalar fields. Dialogue-node graphs and choice
  editing require nested structured literals and references.
- Vectorburn level: enemy profiles, literal corridor sections, duration,
  asteroid count and boss timing. Procedural encounters, transit schedules
  and flight paths require timeline and path editing and a verified
  game-side expansion adapter.
- Vectorburn weapons: friendly/hostile profiles and defaults. Rank-dependent
  lambdas remain opaque. Formula editing and graphing need a safe expression
  model or a trusted native compiler result, not evaluation of project source.

Fairlanes' generated declarations, regression DSL, and the Vectorburn HUD
effect DSL are not separate imported workspaces in this first slice.
Hyperverse currently has no discovered Ruby game-design DSL: its sector
and drone tuning lives in native C++. Leave its source of truth there until
a real design-data extraction is agreed.
