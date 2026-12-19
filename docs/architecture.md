# Workbench architecture

## Design intent

Compile game-design environments from a composable Ruby meta-DSL, rather than implementing a bespoke editor for each game. Existing game DSLs remain authoritative and should be audited before adapters are designed. Do not replace working game DSLs merely to make them fit Crucible.

## Semantic core (proposed)

- Definitions with stable identities and typed properties, units and constraints.
- Parameterized semantic types, including probability, weighted pools, references, curves and sequences.
- Typed relationships, forward/reverse navigation and dependency analysis.
- Operations with declared input/output contracts; observations with meaningful units and shapes.
- Independent affordance registry that resolves inspect/edit/navigate/compare capabilities by semantics, not game-specific names.
- Immutable semantic representation, deterministic serialization, transactional validation, and machine-readable diagnostics.
- Source-aware adapters: preserve unrelated Ruby source, comments and authored expressions; refuse unsupported edits rather than rewrite arbitrary Ruby.

Human editors and CLI/LLM clients must share validation and mutation contracts. Ruby WASM and Carbn are consumers of the core, not owners. Audit native versus WASM behavior with parity fixtures.

## Backend boundary

Rails primarily persists projects, workspace snapshots, experiment definitions, execution status and result metadata. Hotwire provides the shell and server-backed navigation/status; immediate editing and derived state should not require round trips. PostgreSQL is authoritative for durable application records. Git is authoritative for versioned game source; avoid competing writable sources of truth. Redis is optional for ephemeral caches, notifications and progress; do not store authoritative results solely in Redis. Defer job framework selection until actual execution requirements are known.

Native execution must invoke explicit trusted workloads with bounded inputs, resources and cancellation. Treat arbitrary Ruby project source as executable code, not safe data; isolate untrusted execution. Do not reproduce native game rules in Ruby merely for convenience.

## Proving slices

1. Audit Fairlanes DSLs and choose a minimal real content adapter.
2. Prove semantic reuse against a contrasting Hyperverse domain; use Meldritch as a further non-game design check.
3. Implement typed core, validation, introspection and generic affordance resolution with regression tests before UI.
4. Integrate Ruby WASM and Carbn, then persist through Rails.
5. Run a native encounter and expose measurements through the chart specification.

No bespoke game editors in core; specialized affordances may extend the generic registry. Docker-first, GitLab CI only, and no unnecessary infrastructure.
