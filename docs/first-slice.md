# First implementation slice

The independent local gems now expose executable Ruby builders. They do not require Rails, browser libraries or each other.

Core supports scalar semantic aliases, bounded properties, typed references, operation signatures, immutable snapshots, atomic record replacement/deletion, reverse references and basic affordance matching. Operation signatures are descriptive, not executable adapters. Source rewriting, generic parameterized types, arbitrary constraints, native simulation, browser integration and persistence remain unimplemented.

Charts supports named datasets, line/scatter/histogram encoding declarations, brush selection references and linked-filter validation. It emits JSON-compatible data, not a D3 renderer. The initial executable syntax is in the gem specs; the richer proposed syntax in charts.md remains a design target.

Run the gem specs independently or via GitLab CI. The first implementation has not been executed in the connector environment; do not treat it as a verified release.
