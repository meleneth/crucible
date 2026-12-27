# frozen_string_literal: true

require "rails_helper"
require Rails.root.join("overlay_builder/manifest")

RSpec.describe "Project dependency overlays" do
  def overlay
    artifact = "fixture gzip artifact".b
    DependencyOverlay.create!(digest: Digest::SHA256.hexdigest(artifact), ruby_version: RUBY_VERSION,
      manifest: OverlayManifest.normalize([{"url" => "https://github.com/meleneth/fixture"}]),
      resolved: [{"name" => "fixture", "version" => "1.0.0", "url" => "https://github.com/meleneth/fixture.git", "commit" => "a" * 40}],
      lockfile: "fixture lock", artifact: artifact)
  end

  it "normalizes URLs and rejects shell/code and non-GitHub sources" do
    rows = OverlayManifest.normalize([{"url" => "https://github.com/meleneth/fixture", "ref" => "main"}])
    expect(rows.first).to include("name" => "fixture", "url" => "https://github.com/meleneth/fixture.git")
    expect(OverlayManifest.gemfile(rows)).to include('gem "fixture", git: "https://github.com/meleneth/fixture.git", ref: "main"')
    expect { OverlayManifest.normalize([{"url" => "https://example.com/foo"}]) }.to raise_error(OverlayManifest::Invalid)
    expect { OverlayManifest.normalize([{"url" => "https://github.com/a/b", "ref" => "x;system('bad')"}]) }.to raise_error(OverlayManifest::Invalid)
  end

  it "declares compound RubyGems requirements and pinned Git dependencies without loading them" do
    rows = [
      {"name" => "rack", "version" => ">= 3, < 4"},
      {"url" => "https://github.com/meleneth/fixture", "ref" => "main", "require" => "fixture/core"}
    ]
    source = OverlayManifest.gemfile(rows)
    expect(source).to eq(<<~GEMFILE)
      source "https://rubygems.org"
      gem "rack", ">= 3", "< 4"
      gem "fixture", git: "https://github.com/meleneth/fixture.git", ref: "main"
    GEMFILE
    expect(GAST.parse(source).gems.map(&:name)).to eq(%w[rack fixture])
    expect { OverlayManifest.gemfile([{"name" => "rack", "version" => "bad version"}]) }.to raise_error(OverlayManifest::Invalid)
  end

  it "keeps the resolved overlay with each immutable source revision and restores it" do
    project = ProjectWorkspace.create!(name: "Dependency test", starter: "skills")
    workspace = ProjectWorkspace.new(project)
    first = project.head_revision
    dep = overlay
    updated = workspace.set_dependency_overlay(dep, expected_revision_id: first.id)
    second = project.head_revision
    expect(second.source).to eq(first.source)
    expect(updated[:dependency_overlay][:digest]).to eq(dep.digest)
    workspace.save(source: second.source + "\n# edit\n", meta_source: second.meta_source, seeds: second.seeds, expected_revision_id: second.id)
    expect(project.head_revision.dependency_overlay_id).to eq(dep.id)
    workspace.restore(revision_id: first.id, expected_revision_id: project.head_revision.id)
    expect(project.head_revision.dependency_overlay_id).to be_nil
    expect(second.reload.dependency_overlay_id).to eq(dep.id)
    expect { workspace.set_dependency_overlay(dep, expected_revision_id: first.id) }.to raise_error(ProjectWorkspace::Conflict)
  end
end
