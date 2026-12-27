# Dynamic project Ruby dependencies

Open the **Dependencies** tab, paste a public HTTPS GitHub repository URL,
and click **Add dependency & build**. The repository basename is the default
gem name; override it if the gemspec has a different name. An optional Git ref
can pin a commit or branch. For RubyGems, leave the URL blank and enter the gem
name and optional version constraint. The optional require path is loaded at
guest startup; otherwise use ordinary Ruby `require` in project code.

No per-project image or WASM rebuild happens. A single generic native Ruby
builder, installed alongside Rails, resolves and installs dependencies in a
temporary Bundler workspace on demand. GAST declares the temporary Gemfile from
validated dependency intent; Bundler resolves and installs it. Its output is a portable RubyGems home
(gems, gemspecs and assets), a manifest, resolved versions/Git commits and
Gemfile.lock. A gzip JSON archive contains base64 file bytes; SHA-256 identifies
the immutable artifact. Limits: 12 direct dependencies, 12,000 files, 12 MiB
uncompressed gem files, 8 MiB compressed, 90 seconds per builder command.
Pure Ruby gems only; no native libraries, symlinks, or nonportable file names.
A Git repository must contain a gemspec. Private repositories are intentionally
not supported yet; the builder receives no GitHub token or app credentials.

Every dependency change appends a project revision referencing the new overlay.
Source/meta-source, seeds, and previous revisions are preserved. Source edits
retain the overlay; revision restoration restores the exact overlay. Refresh
resolves the manifest again, including branch refs. Identical artifacts share
one stored digest. Failed builds and stale revision writes leave the current
project intact. Builds are synchronous and bounded in this first version.

Opening a dependency-enabled project shows a modal displaying **all resolved
sources**, their versions/commits and the artifact SHA-256. Clicking Load &
execute verifies the download and metadata, then starts a dedicated opaque
origin sandboxed iframe and blob worker with deny-network CSP. The WASM binary
is the same one used by the static workbench; the guest mounts only the
overlay's project gem home. It activates exact resolved versions with RubyGems
and evaluates the current project source. Results and stdout appear as text in
Dependencies. Run current DSL repeats execution in the guest. Declining leaves
normal Prism-backed editing available; the guest is disposed on reload or
navigation. The trusted Carbn/Prism worker and Rails process never execute
dependency or project Ruby. Runtime-derived graph projections are not yet
connected to the Meta-DSL; the guest result is diagnostic output, not trusted
semantic validation. A native source grammar is needed to save arbitrary
project Ruby using the source-preserving editor.

## Deployment

The Compose backend definition includes the generic overlay-builder with its
own outbound network and a shared Unix socket (read-only mount in Rails);
no Docker socket, app secret, or database mount is provided. The local
Devastation deployment script also builds the generic builder image and
deploys a separate ClusterIP service with no service account token, read-only
root, resource limits, and network policy. Its egress policy depends on CNI
enforcement; in clusters without enforcement do not treat it as a hostile
multi-tenant service. A malicious gemspec can execute **during native build**
with the builder's process/network capabilities; the builder is intended for
trusted dependencies, not arbitrary users' hostile packages. Never provide
production credentials or expose its socket/port publicly. The browser guest
adds independent isolation and a 15-second execution timeout, not a guarantee
against arbitrary browser/runtime vulnerabilities.

Use the existing deploy/build workflow once after upgrading Crucible. Thereafter
adding dependencies, refreshing, and executing projects requires no image builds.
The existing WASM build smoke now tests a real project gem in the guest using the
exact shipped binary.

## Rendering SVG artifacts

A project DSL may return an SVG string or an object responding to `svg`. The isolated guest extracts at most 2 MiB of SVG and returns it as an image artifact. The workbench displays it via a revocable blob URL on an image element, never as inline document markup. The renderer requires the normal dependency approval for each project load.
