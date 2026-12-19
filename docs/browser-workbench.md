# Persistent browser workbench

Open the backend root (/projects) and create a named project from the
synthetic Rovlem progression fixture or an empty dataset. /workbench redirects
to the project list. /up remains the health endpoint. The workbench renders
a saved project using Rails, Hotwire/Stimulus, and a reusable JavaScript
graph renderer. There is no dependency on Carbn or Ruby WASM for this slice.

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
relationships through the inspector. Definitions with required relationships
must currently be created in the source editor. Existing properties can be
edited using their declared primitive types. Deleting a record is rejected if
any references remain; historical revisions retain the record.

Many-valued relationship editors expose schema-approved target candidates,
attribute descriptors, current members, compact tokens and editability mode
from Source. Add, move and remove operations send a revision-local sequence
of retained indices and explicit insertions. Compact edits preserve statement
line trivia; canonical collection edits replace the literal and can reformat
its contents. Ambiguous compact layouts are refused. Optional absent fields
without a compact grammar remain source-only. The projection and audit are
regenerated after every saved operation, and stale writes are rejected.

The browser keeps the last saved revision and an editable draft. Save source
commits a validated draft; invalid drafts remain unsaved and the last saved
projection stays visible. Reload saved explicitly discards draft text and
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
authorization, and larger catalog scaling remain future work. The current
renderer uses local SVG layout rather than D3. Carbn and Ruby WASM are
optional future consumers, not prerequisites for normal Rails/Hotwire.
