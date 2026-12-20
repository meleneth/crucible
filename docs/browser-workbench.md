# Persistent browser workbench

Open the backend root (/projects) and create a named project from the
synthetic Rovlem progression fixture or an empty dataset. /workbench redirects
to the project list. /up remains the health endpoint. The workbench renders
a saved project using Rails, Hotwire/Stimulus, and a reusable JavaScript
graph renderer. A dedicated browser worker runs Carbn and the shared Crucible projection adapter in Ruby WASM. Rails remains the persistence and authoritative validation boundary; the HTTP preview endpoint is a fallback.

## Durable source authority

PostgreSQL's primary database stores two tables:

- projects: identity, name, lab contract and timestamps.
- project_revisions: project identity, monotonically increasing revision
  number, immutable source bytes (UTF-8 text), SHA-256 digest, starting
  resource identities, and creation time.

Project source is authoritative. Every graph, inspector, coverage matrix and
audit result is reconstructed by the Ruby core. Seed identities are persisted
as analysis context, not a second copy of game content. ProjectWorkspace
validates a candidate with the current lab grammar before appending it.

The head is the highest numbered revision, not a separately writable graph
or content table. A writer submits that revision's UUID as its expected head,
distinct from the source digest used by Source's AST transactions. PostgreSQL
serializes writes using a row lock on the project, and the head is re-read
without the Rails query cache under that lock. The unique project/number
constraint is an additional guard. This prevents stale overwrites even when
only seeds have changed or source has returned to a historical digest. An
identical source and seed save is a no-op. Normal application writes never
modify or delete historical revisions.

Revision history is available for every project. Restoring a historical
revision validates it against the current lab and appends it as a new
revision (or no-ops if already identical). Source export downloads the saved
head as plain Ruby DSL text. No arbitrary Ruby source is evaluated.

The development/production primary PostgreSQL volume is the durable storage.
Run migrations before using the new routes. Do not remove the database
volume. The existing generated Docker server entrypoint runs db:prepare
when starting Rails. This does not replace database backups.

## Transport

- GET /projects presents project creation and loading.
- GET /projects/:id/initial loads the current persisted revision and snapshot.
- POST /projects/:id/preview_source accepts draft source, seeds and the expected head; validates and projects without persisting.
- POST /projects/:id/save_source accepts source, seeds and expected_revision_id.
- POST /projects/:id/edit_source accepts an expected_revision_id, source
  digest and an AST edit operation. The server reads the saved source and
  seeds; it never trusts client-submitted source for these edit operations.
- GET /projects/:id/revisions browses history.
- POST /projects/:id/revisions/:revision_id/restore restores to a new head.
- GET /projects/:id/source exports the current source.

A stale head returns HTTP 409 for JSON edits/saves. Invalid source/edits
return 422 without appending a revision. CSRF protection remains enabled.
No account authentication/authorization is implemented: this is intended
for the private development/local instance, not an Internet-exposed
multi-user authoring service.

The Ruby core owns all semantic interpretation. Workbench snapshots include
an optional inspector catalog so node, coverage and audit selection are local.
The catalog is bounded (200 records, 64 KiB source) in the initial adapter;
large projects will need lazy inspector projection. Source and seed changes
use HTTP and commit immediately on successful validation.

The content browser includes all authored records, not just graph participants.
Create a record from its schema-defined primitive properties, then attach
relationships through the inspector. Required single and collection relationships can be provided in the creation
form. Existing and optional properties can be edited using their declared
primitive types; single relationships can be set or cleared. Absent canonical
fields are inserted only at unambiguous standalone declaration closing lines. Deleting a record is rejected if
any references remain; historical revisions retain the record.

Many-valued relationship editors expose schema-approved target candidates,
attribute descriptors, current members, compact tokens and editability mode
from Source. Add, move and remove operations send a revision-local sequence
of retained indices and explicit insertions. Compact edits preserve statement
line trivia; canonical collection edits replace the literal and can reformat
its contents. Ambiguous compact layouts are refused. Absent canonical collections also support insertion when the declaration has
an unambiguous insertion point. The projection and audit are
regenerated after every saved operation, and stale writes are rejected.

The browser keeps the last saved revision and an editable draft. Every input event updates draft status immediately and schedules browser-local validation without an HTTP round trip. The worker queue has one running and at most one latest pending preview; superseded responses are ignored. If the worker is unavailable, a 150ms debounce starts a non-persisting server preview. Valid drafts update the projection without replacing the textarea; invalid drafts retain the last valid projection. Save source commits a validated draft. Reload saved explicitly discards draft text and
loads the latest durable revision. Browser/Turbo navigation warns about
unsaved drafts. A conflict leaves the draft intact for copying or merging.
Selections are ephemeral; valid source and seeds survive reload/restart.

## Verification

From the repository root with Node available:

    node --test backend/spec/javascript/*_test.mjs

In the existing Ruby/PostgreSQL test environment:

    cd backend
    bin/rails db:prepare
    bundle exec rspec spec/models/project_revision_spec.rb spec/requests/workbenches_spec.rb

Also run the existing Crucible gem suites. Node tests cover local selection,
cycle/empty layout, revision-bearing edit requests, conflict and validation
error handling, and staged seeds. Request/model specs cover project creation,
reload, seed-only revision conflicts, source-authoritative edits, invalid
source, rename, history/restoration, export, project isolation and immutable
revisions.

## Next

Multiple lab contracts and grammar version migration, mixed-field atomic
structural transactions, projects with multiple source files, Git-backed import/export,
authorization, and larger catalog scaling remain future work. The renderer uses local SVG layout rather than D3. Carbn owns the presentation region dependency graph and browser draft projection. Real RetroUI ViewComponents still originate in Rails; the JavaScript adapter handles DOM and HTTP. The same WorkbenchPreview source is used on both sides. The browser parses the entire bounded source with Prism, while Carbn invalidates only changed presentation regions. Rails independently validates all writes.

## Workspace tabs and categories

Records, Categories, Dependencies, Audit and DSL source are RetroUI tabs. The
inspector is shared across tabs. Categories are DSL declarations, e.g.

    category :herbs do
      display "Herbs"
    end

Existing item category symbols remain valid and appear as inferred options.
Declare them to persist a display label and retain them without items. The
category editor renames the identity and all matching item fields in a single
saved revision; deletion requires reassignment first. Raw DSL may still author
implicit category symbols for compatibility. Structured edits use catalog choices.

### Exact runtime compatibility

The Rails and browser interpreters must use the same stable Ruby and Prism
versions. The current pins are Ruby 4.0.10 and Prism 2.3.0. The stable
ruby.wasm JS bridge and cross-compiler are 2.10.1. The upstream prebuilt
Ruby 4.0 package is not used: its interpreter is Ruby 4.0.0 and its Prism
version is 1.7.0. The Docker build has a separate cached cross-compilation
stage using the official Ruby source archive with a verified SHA-256,
and packages the same locked Prism gem. The actual VM version is verified
both at asset build time and at worker startup; a mismatch is a hard build
failure, not a permitted compatibility mode.

For manual builds, use the same native Ruby specified by backend/.ruby-version,
run `bash frontend/build-runtime /absolute/path/to/ruby.wasm` from backend,
then `CRUCIBLE_WASM_RUNTIME=/absolute/path/to/ruby.wasm bash frontend/build`.
Docker does this automatically. The `wasm-versions` stage reads the manifests
and passes only the exact Ruby, Prism and @ruby/wasm-wasi versions to
`wasm-build`. With the Docker cache available, unrelated Gemfile, lockfile
and frontend dependency changes reuse the compiled runtime. Changing one
of those three versions, the toolchain or the build script recompiles it. The build installs npm dependencies using
the committed lockfile and runs the actual packaged VM against native Ruby
reference projections before activating generated assets. Assets are
content-addressed under public/carbn and are not committed.

Check the workbench root's data-reactivity attribute for carbn, loading, or
fallback. The browser projection never evaluates authored Ruby. Structured
AST operations still save through the Rails endpoint; explicit source saves
continue to use expected revision IDs and server validation.

## Contract-defined analysis views

Project snapshots now expose `charts` keyed by the same named views as
`snapshot.views`; there is no single implicit chart. The core generates the
record authoring catalog independently of whether the contract declares an
analysis inspector. An edge attribute edit supplies the view name and the
revision-local edge index; Rails recomputes that exact named projection.

The analysis workspace mounts the declared dependency, coverage and audit
cards in contract order using RetroUI ViewComponent markup. The record
inspector remains an authoring surface; its analysis details appear when
content_inspector is declared. Switching views is browser-local, retains
individual selection state and does not create project revisions. All views
use the same saved project and starting-resource context. Core and browser
projection support arbitrary panel subsets, with the current browser adapter
limiting one panel of each kind per view and eight views per project.
