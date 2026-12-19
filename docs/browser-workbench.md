# First browser workbench

Open the backend root or /workbench. /up remains the health endpoint.
This is a session-only preview of the synthetic Rovlem progression fixture.
It is not persistent project storage, a full adapter for the real Rovlem
runtime, or a multi-user authoring service.

The Ruby core owns Source parsing, semantic validation, dependency graph,
reachability, coverage, audit and workbench snapshots. An optional inspector
catalog contains the existing inspector projection for every node in a view,
so selecting graph nodes, coverage rows and audit findings requires no HTTP
request. The catalog is deliberately bounded in the preview adapter (200
records, 64 KiB source). Large projects will need lazy inspector projections.

Rails supplies a stateless JSON transport:
- GET /workbench/initial provides the fixture and starting resources.
- POST /workbench/preview validates supplied source and starting resources.
- POST /workbench/edit accepts the same source, seeds, source revision and a
  numeric edge-attribute or identity-rename operation.

The edit endpoint resolves the edge or identity against the submitted
Source, validates its revision, and uses Source#edit or Source#rename. The
revision is a guard relative to the supplied document, not a durable
compare-and-swap against persisted storage. No Ruby project code is evaluated,
no source is written to disk and no secondary graph record is persisted.
CSRF protection remains enabled by Rails.

The Stimulus controller delegates browser concerns to a reusable ES module:
a directed SVG layout over the chart gem's validated graph specification,
linked selection, numeric edit forms, identity rename, source draft editing,
and seed selection. The audit categories are rendered from Ruby results,
not recomputed in JavaScript. Graph layout ranks DAG nodes and displays
cyclic/remaining nodes separately; it is not a semantic cycle detector or
a complete graph-layout engine.

The browser maintains the last valid source, draft and selection in memory.
An invalid preview leaves the graph and draft intact; edits cannot target
a stale graph while there is an unapplied draft. Reload/reset restores the
fixture. Clearing or changing starting resources on a dirty draft stages
that change until the next successful preview.

## Verification

From the repository root with Node available:

    node --test backend/spec/javascript/*_test.mjs

In the existing Ruby test environment:

    cd backend
    bundle exec rspec spec/requests/workbenches_spec.rb

Run the existing crucible gem tests as well. Node tests exercise layout,
cycles, empty graphs, local selection, revision-bearing edit requests,
draft error handling and staged seeds. Rails request specs cover the
fixture endpoint, source-authoritative edit, rename, invalid source and
stale revisions.

## Boundary / next

This is the first interactive renderer, not the intended final Ruby WASM /
Carbn or D3 integration. No new external assets or runtime dependencies were
added. Ruby computations currently use HTTP on edits and seed changes;
selection alone remains local. Migrate the transport to native/WASM parity
once a local client runtime is available, keeping the same source and snapshot
contracts. D3 layout, compact member editing controls (the core transaction
already exists), multiple views/labs, persisted source revisions, and richer
affordance-driven field editors remain outstanding.
