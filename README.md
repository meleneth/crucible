# Crucible

A Ruby meta-DSL and semantic workbench compiler for game and other authored domains. Game-specific DSLs remain authoritative; Crucible describes their types, relationships, constraints, operations and observations. Human interfaces and machine clients consume the same semantic contracts.

## Development

The Rails backend, PostgreSQL, Redis and both local gems live in this checkout.
Run the Docker Compose wrappers from the repository root. Rebuild the backend
image after changing local gems.

- `./dc_test` runs the test environment.
- `./dc_dev` runs the development environment.
- `./dc_prod` runs the production environment.

For production, copy `production.env.example` to `production.env` and replace
each password placeholder in both the password and its database URL.

## Host ports

Starting port: `11000`. Each generated host port is
reserved in increments of ten. Internal container ports are unchanged.

- test `POSTGRES_POSTGRES_PORT=11000`
- test `BACKEND_WEB_PORT=11010`
- development `POSTGRES_POSTGRES_PORT=11020`
- development `BACKEND_WEB_PORT=11030`
- production `POSTGRES_POSTGRES_PORT=11040`
- production `BACKEND_WEB_PORT=11050`
- production `POSTGRES_CACHE_POSTGRES_PORT=11060`
- production `POSTGRES_CABLE_POSTGRES_PORT=11070`
- production `POSTGRES_QUEUE_POSTGRES_PORT=11080`

## Scaffold

[generate_project.rb](generate_project.rb) defines the original scaffold.
It was generated with Mobilis at `ccaa6a5`. To reproduce it with the installed
Mobilis gem and Docker, run these commands from the repository root:

```sh
script="$PWD/generate_project.rb"
workdir="$(mktemp -d)"
(cd "$workdir" && ruby -I"$(gem env home)/gems/mobilis-0.0.core/lib" "$script")
```

Inspect `$workdir/generate` before importing changes. Mobilis recreates its
output directory on each run.

## Architecture

- Crucible core gem: browser- and Rails-independent semantic model, validation, editing and introspection.
- Crucible Charts gem: reusable visualization DSL and versioned data-only intermediate representation for D3.
- Ruby WASM and Carbn: intended client-side authoring and reactive projections.
- Rails/Hotwire: persistence adapter, application shell and durable execution coordination. UI theme: [RetroUI Rails](backend/app/assets/tailwind/retro_ui/README.md), pinned vendored Tailwind tokens and widget recipes.
- PostgreSQL: durable data. Redis: optional disposable caches, notifications and transient progress.
- Native game runtimes: authoritative simulation, compilation and rendering.

No OpenTelemetry stack or Kubernetes resources in the initial scaffold. No GitHub Actions; GitLab CI only.

Open the development backend at `/` to create and load durable progression projects.
The **Rovlem skill progression** starter includes mining, smithing, actions,
typed level requirements and XP/hour queries. Migration
`20261226001000_reset_projects_and_seed_skill_progression` intentionally deletes
all prior projects and revision history, then creates this example as a
validated revision in one transaction. It is irreversible. Running
`db:seed` on an empty database creates the example without deleting anything. See [browser workbench](docs/browser-workbench.md) for persistence, transport and verification commands.

See [dynamic dependency overlays](docs/dependency-overlays.md) for project-specific Ruby gems, on-demand builds and explicit isolated runtime approval.

See [native DSL imports](docs/native-imports.md) for the pinned Fairlanes and Vectorburn projects and partial source-preserving editors.

See [authored workspace contracts](docs/meta-source.md) for the Meta-DSL editor and atomic contract/source revision model.

See [workbench contracts](docs/workbench.md) for linked presentation projections and structural compact-member edits.

See [language layers](docs/language-layers.md) for reusable vocabulary, independent grammar and projection composition.

See [dependency projections](docs/dependencies.md) for the implemented progression graph and audit contracts.

See [architecture](docs/architecture.md) and [chart DSL proposal](docs/charts.md). These are design contracts, not claims of implemented capabilities.

## Local cluster

Run `bin/deploy-devastation` from a clean commit to publish the Rails image to
the local registry and deploy it to `kind-devastation`. The root opens the project library.
Deployment succeeds only when HTTP redirects to `https://crucible.deva.station/up`
and the Rails health endpoint returns 200 over trusted HTTPS.

The host needs Devastation DNS and Istio registration at `172.30.42.106`,
Docker, kubectl, Terraform and the sibling `../cluster-ops` checkout (override
with `CLUSTER_OPS`). The script uses its pinned deva-service module with
separate local state in `deploy/terraform.tfstate`. Preserve that state.
The `crucible` namespace retains the `postgres` PVC and `crucible-runtime`
Secret across deploys. Redis is disposable. Rails prepares the primary,
queue, cache and cable databases on startup.
