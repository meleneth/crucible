# Source-authoritative authoring

The canonical Ruby authoring grammar is derived from the domain meta-DSL:
a definition call takes a symbol identity and a block of field calls, each
with exactly one literal argument. Properties and relationships are resolved
by the domain schema. Source is parsed with Prism, never evaluated.

Crucible::Source (require "crucible/source") projects the complete document
into a validated immutable Workspace. Field and declaration ranges are byte
offsets. edit accepts a map of [[definition, identity], field] addresses to
replacement values and an optional expected_revision SHA256. It patches
only selected literal spans in reverse offset order, reparses, and validates
the entire candidate before returning a new immutable Source. A failed edit
cannot modify the original. Callers persisting source must separately compare
the current stored revision and atomically publish the new bytes.

The Workspace transaction API remains useful for experiments; it is not a
persistence API for authored projects. Rails must persist source or Git
revisions, not independently writable semantic rows. Browser/CLI operations
must use the same structural editing contract.

Current slice deliberately rejects arbitrary Ruby expressions, unknown calls,
duplicate definitions and fields, interpolation, splats and dynamic grammar.
It does not yet edit inside an array/hash literal, insert/remove/reorder
declarations or fields, support multiple source files, or adapt existing
Fairlanes DSL syntax. Replacing an entire collection literal may change its
internal formatting; bytes outside that literal are unchanged. Do not
advertise lossless nested editing until implemented.

Prism is a runtime dependency of the core gem. Native/WASM parity and Docker
integration require verification. Regression specs are provided but have not
been run in this connector environment.
