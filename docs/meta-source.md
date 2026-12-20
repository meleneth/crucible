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
forms of the existing trusted builders. A symbol property with
`catalog: :classification` selects a managed catalog definition having
one string display property. The category editor discovers its definition
and all referencing fields through the contract rather than knowing item
or category by name.

Rovlem, Fairlanes design lab and custom domain are starter options. The
Fairlanes template is a design fixture, not a native runtime or DSL adapter.

## Current boundaries

The browser shell supports up to eight named dependency views with any subset
of the four current panel kinds (one panel per kind per view). Analysis cards
are ordered and titled by the compiled view. Switching views and selecting
records are local operations; graph and coverage selections are independent
unless synchronize_selection is declared. The source-authoring inspector
remains accessible in every view. Starting resources are shared project
context and each view reports ignored resources. One catalog definition is
supported.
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
operations remain unchanged until a reviewed promotion. Other workbench
panels still use their existing compiled view contract; general-purpose
component bindings for project records and analysis are a subsequent step.
