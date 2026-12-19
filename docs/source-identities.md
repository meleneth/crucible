# Semantic identity operations

Source.member_address(key, field, target, *path) resolves a unique typed
relationship member to a revision-local nested source address. Targets are
[definition, identity] pairs even for monomorphic relationships. Missing
and duplicate targets are rejected, rather than guessing which occurrence
to edit. For repeated occurrences, model individually identified placements
or use an explicit revision-local index. Resolve again after reordering.

Source.rename(key, new_id, expected_revision:) atomically patches the
declaration identity and all schema-declared references in the document.
It supports single/many, monomorphic/polymorphic and attributed references.
Only identity literals change; comments, symbol-valued properties and
same-named records of other types remain unchanged. Existing identity
collisions are rejected. The final candidate is reparsed and validated.

These operations cover the canonical single-document DSL, not arbitrary
Ruby references, external files or game adapters. Stable entry identities
for duplicate target occurrences, cross-file renames and lossless
collection insertion/removal/reordering remain future work.
Regression specs are written but not executed in the connector.
