# Nested source transactions

Crucible::Source indexes literal AST nodes recursively. A field address is
[[definition, identity], field, *path], with integer array indices and
symbol hash keys. All addresses resolve against one immutable revision.

```ruby
updated = document.edit(
  { [[:location, :forest], :resources, 0, :attributes, :weight] => 75 },
  expected_revision: document.revision
)
```

Only the selected literal is replaced, not its containing collection.
Unchanged source bytes remain unchanged. Indices are revision-local
addresses, not permanent identities; do not reuse them after another edit.

A transaction may also insert complete declarations at EOF and remove
existing declaration AST spans. Insertion uses canonical formatting.
Removal leaves whitespace and comments outside the declaration span alone;
comments inside a deleted declaration are removed with it. Changes,
insertions and removals validate together against the final candidate.
Overlapping source patches are rejected, including ancestor/descendant
edits. All declarations still use the restricted canonical grammar.

Next: stable collection-entry selectors, field insertion/removal, collection
member insertion/removal/reordering with explicit trivia ownership, rename
operations, multi-file snapshots and adapter grammars. Existing game DSLs are
not yet supported. Regression specs have not been executed.
