# Crucible

A Ruby meta-DSL and semantic workbench compiler for game and other authored domains. Game-specific DSLs remain authoritative; Crucible describes their types, relationships, constraints, operations and observations. Human interfaces and machine clients consume the same semantic contracts.

## Bootstrap

The checked-in [Mobilis definition](mobilis.rb) declares a full Rails backend, PostgreSQL, Redis and two local Ruby gems. Run it once using the current Mobilis core checkout from a disposable working directory, not from inside the Crucible checkout:

```sh
# Set absolute paths to your two checkouts.
export MOBILIS_HOME=/path/to/mobilis
export CRUCIBLE_HOME=/path/to/crucible
cd "$MOBILIS_HOME"
bundle install
workdir="$(mktemp -d)"
cd "$workdir"
BUNDLE_GEMFILE="$MOBILIS_HOME/Gemfile" bundle exec ruby -I"$MOBILIS_HOME/lib" "$CRUCIBLE_HOME/mobilis.rb"
```

Mobilis materializes a generated tree and invokes Docker. Inspect its output before importing it into this repository. Do not regenerate over authored files: Mobilis generation can delete and recreate its output directory. Use the generated dc_dev, dc_test and dc_prod wrappers thereafter. Rebuild backend images after changing local gems.

The scaffold definition uses documented Mobilis APIs but has not yet been executed or integration-tested. Verify the generated Hotwire installation and Redis environment wiring.

## Architecture

- Crucible core gem: browser- and Rails-independent semantic model, validation, editing and introspection.
- Crucible Charts gem: reusable visualization DSL and versioned data-only intermediate representation for D3.
- Ruby WASM and Carbn: intended client-side authoring and reactive projections.
- Rails/Hotwire: persistence adapter, application shell and durable execution coordination.
- PostgreSQL: durable data. Redis: optional disposable caches, notifications and transient progress.
- Native game runtimes: authoritative simulation, compilation and rendering.

No OpenTelemetry stack or Kubernetes resources in the initial scaffold. No GitHub Actions; GitLab CI only.

See [architecture](docs/architecture.md) and [chart DSL proposal](docs/charts.md). These are design contracts, not claims of implemented capabilities.
