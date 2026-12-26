# Language layers

Crucible distinguishes semantic vocabulary, domain composition, source grammar,
projection and affordance resolution. The first four compile into contracts;
the project author writes source in a grammar, not the underlying data format.

## Vocabulary

Trusted definition code can declare reusable named relationship concepts.
Concepts are immutable, and can be reused by several domains. Targets and
attribute type names resolve against each consuming domain when used.

    vocabulary = Crucible.vocabulary do
      semantic :ingredient do
        references :item
        role :consumes
        collection
        attribute :quantity, :positive_count
      end
      semantic :product do
        references :item
        role :produces
        collection
        attribute :quantity, :positive_count
      end
    end

A concept compiles to the existing relationship contract; it retains its
concept identity separately from its dependency role and structural kind.
Use optional for absent fields, alternatives for any-of input collections,
kind for reference/membership/containment/connection, and uses(name, concept)
for generic composition. Role-specific composition methods (consumes,
produces, requires, capability, cost, unlocks) check concept-role agreement.

    domain = Crucible.domain(:workshop, vocabulary: vocabulary) do
      semantic_type :positive_count, base: :integer, minimum: 1
      definition :item do
        property :display, :string
        property :category, :symbol
      end
      definition :recipe do
        consumes :ingredients, :ingredient
        produces :products, :product
      end
      projection :production do
        processes :recipe
        focus :item
        peers do
          same :category
        end
      end
    end

The projection compiles into the existing dependency view and uses the same
graph engine. Role filtering is optional (roles :consumes, :produces, etc).
Criteria are same-type property equality, not inferred taxonomy.
This projection builder currently supports dependency views only.

## Grammar

Domain contracts are independent of the syntax used by the project author.
A separate grammar describes compact source calls:

    grammar = Crucible.grammar(domain) do
      declaration :recipe do
        entry :consumes, into: :ingredients do
          target
          attribute :quantity
        end
        entry :produces, into: :products do
          target
          attribute :quantity
        end
      end
    end

The nested entry declarations name positional arguments in their authored
order. An attributed relationship can also bind named attributes as keywords:

    entry :requires, into: :requirements do
      target
      keyword :level
    end

This accepts `requires :smithing, level: 40` for a collection targeting skills
with a typed `level` attribute. Multiple calls compose in source order. Named
arguments may be mixed with positional attributes; optional keyword attributes
can be omitted. Unknown or duplicate keywords, splats and executable
expressions are rejected. Structural editing emits keyword spelling, and
attribute edits retain the original source formatting and comments.

The grammar compiler validates all required attributes, argument paths,
collection cardinality and token collisions against the domain. A simple
field :label, into: :display declaration aliases a one-literal field.

An example of authored source:

    item :ore do
      display "Iron ore"
      category :ore
    end
    item :iron do
      display "Iron bar"
      category :bar
    end
    recipe :smelt do
      consumes :ore, 2
      produces :iron, 1
    end

Parse using Crucible::Source.new(domain, text, grammar: grammar). No authored
Ruby runs; Prism parses literal nodes only. Multiple compact calls aggregate
into a single semantic collection, in source order. The canonical grammar
remains available when no grammar is supplied, and canonical field spellings
are accepted alongside compact fields (but not mixed within the same field).

A compact call is not a canonical array literal, so Source indexes its
argument bytes under their semantic paths. The dependency graph still
emits revision-local member addresses; edit a target or attribute literal
or rename a record exactly as for canonical source. Source preserves the
grammar when reparsing after edits. It validates the entire candidate.
Whole compact collection literal replacement remains deliberately rejected.
Use Source#edit_members for structural compact member operations. It owns
standalone statement lines with explicit trivia rules. Existing
declaration insertion emits canonical spelling, which this grammar accepts.
Grammar adapters for nested requirement blocks or arbitrary existing game
DSLs are not implemented.

## Affordances

The existing registry now resolves relationship affordances against named
concept, dependency role and relationship kind, in addition to property
semantic type/base. Authors need not embed presentation properties or editor
choices in their game source. The registry is not a browser UI. The independent workbench compiler resolves
its field affordance contracts at compile time.

## Proving fixture

    require "crucible"
    require "crucible/source"
    domain = Crucible::Labs.rovlem_progression
    grammar = Crucible::Labs.rovlem_progression_grammar(domain)
    doc = Crucible::Source.new(domain, Crucible::Labs.rovlem_compact_source, grammar: grammar)
    doc.dependency_report(:production)

The previous canonical Rovlem fixture and its regression coverage remain.
The synthetic compact fixture exercises aliases, repeated input/output calls,
AND/OR capability groups, source-aware edits, reference renames and identical
graph projection from canonical and compact spelling.

See [Workbench contracts](workbench.md) for the presentation DSL and structural
compact source transactions. Nested boolean expressions, grammar-driven
widget implementations and interactive browser rendering remain future work.
