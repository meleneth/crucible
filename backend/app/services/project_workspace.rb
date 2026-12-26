# frozen_string_literal: true

# The database persists immutable, validated source snapshots and their
# starting-resource context. Derived graphs are never durable records.
class ProjectWorkspace
  class Conflict < StandardError
    attr_reader :current_revision_id

    def initialize(revision)
      @current_revision_id = revision.id
      super("Project changed elsewhere (current revision #{revision.number}). Your draft was not saved. Copy your draft before reloading the saved source.")
    end
  end

  def self.create!(name:, starter:)
    candidate = case starter
    when "fixture" then WorkbenchPreview.new.initial
    when "skills" then WorkbenchPreview.new(meta_source: Crucible::Labs.rovlem_skills_meta_source).preview(source: Crucible::Labs.rovlem_skills_source, seeds: [])
    when "empty" then WorkbenchPreview.new.preview(source: "", seeds: [])
    when "custom" then WorkbenchPreview.new(meta_source: Crucible::Labs.custom_meta_source).preview(source: "", seeds: [])
    when "meta_language" then WorkbenchPreview.new(meta_source: Crucible::MetaLanguage::CONTRACT_SOURCE).preview(source: Crucible::MetaLanguage::DESCRIPTION_SOURCE, seeds: [])
    when "fairlanes" then WorkbenchPreview.new(meta_source: Crucible::Labs.fairlanes_meta_source).preview(source: "", seeds: [])
    else
      native = Crucible::Labs.native_import(starter)
      WorkbenchPreview.new(meta_source: native.fetch(:meta_source)).preview(source: native.fetch(:source), seeds: [])
    end
    Project.transaction do
      project = Project.create!(name: name, lab: candidate.fetch(:contract).fetch(:domain).fetch(:name).to_s)
      append!(project, 1, candidate)
      project
    end
  end

  # Additive, idempotent import. Existing authored projects remain untouched.
  def self.seed_native_imports!
    Crucible::Labs::NATIVE_IMPORTS.each do |starter, spec|
      next if Project.exists?(lab: starter)
      create!(name: spec.fetch(:name), starter: starter)
    end
  end

  def self.append!(project, number, candidate, overlay: nil)
    project.revisions.create!(number: number, source: candidate.fetch(:source),
      source_digest: candidate.fetch(:revision), meta_source: candidate.fetch(:meta_source),
      meta_digest: candidate.fetch(:meta_revision), seeds: normalize_seeds(candidate.fetch(:seeds)), dependency_overlay: overlay)
  end

  def self.normalize_seeds(seeds)
    seeds.map { |key| key.map(&:to_s) }
  end

  def initialize(project)
    @project = project
  end

  def load
    revision = @project.head_revision
    envelope(revision, validated_candidate(revision))
  end

  # Draft previews are disposable and never append a revision.
  def preview(source:, seeds:, expected_revision_id:, meta_source: nil)
    base = @project.head_revision
    check_head!(base, expected_revision_id)
    engine(meta_source || base.meta_source).preview(source: source, seeds: seeds).merge(base_revision_id: base.id)
  end

  def save(source:, seeds:, expected_revision_id:, meta_source: nil)
    base = @project.head_revision
    check_head!(base, expected_revision_id)
    candidate = engine(meta_source || base.meta_source).preview(source: source, seeds: seeds)
    commit(candidate, expected_revision_id)
  end

  def edit(operation:, source_revision:, expected_revision_id:)
    base = @project.head_revision
    check_head!(base, expected_revision_id)
    raise Crucible::Invalid, "Stored source or revision digest mismatch" unless source_revision == base.source_digest
    candidate = engine(base.meta_source).edit(source: base.source, seeds: base.seeds,
      revision: source_revision, operation: operation)
    commit(candidate, expected_revision_id)
  end

  def restore(revision_id:, expected_revision_id:)
    check_head!(@project.head_revision, expected_revision_id)
    selected = @project.revisions.find(revision_id)
    candidate = validated_candidate(selected)
    commit(candidate, expected_revision_id, overlay: selected.dependency_overlay)
  end

  def set_dependency_overlay(overlay, expected_revision_id:)
    base = @project.head_revision
    check_head!(base, expected_revision_id)
    commit(validated_candidate(base), expected_revision_id, overlay: overlay)
  end

  private

  def engine(meta_source)
    WorkbenchPreview.new(meta_source: meta_source)
  end

  def validated_candidate(revision)
    candidate = engine(revision.meta_source).preview(source: revision.source, seeds: revision.seeds)
    unless candidate.fetch(:revision) == revision.source_digest && candidate.fetch(:meta_revision) == revision.meta_digest
      raise Crucible::Invalid, "Stored source digest mismatch"
    end
    candidate
  end

  def check_head!(current, expected)
    raise Conflict.new(current) unless expected.is_a?(String) && expected == current.id
  end

  def commit(candidate, expected, overlay: :preserve)
    @project.with_lock do
      current = @project.head_revision
      check_head!(current, expected)
      overlay = current.dependency_overlay if overlay == :preserve
      # Compare bytes as well as digest; seed-only edits are real revisions.
      seeds = self.class.normalize_seeds(candidate.fetch(:seeds))
      if current.source == candidate.fetch(:source) && current.meta_source == candidate.fetch(:meta_source) && current.seeds == seeds && current.dependency_overlay_id == overlay&.id
        envelope(current, candidate)
      else
        revision = self.class.append!(@project, current.number + 1, candidate, overlay: overlay)
        @project.touch
        envelope(revision, candidate)
      end
    end
  end

  def envelope(revision, candidate)
    candidate.merge(project_id: @project.id, revision_id: revision.id, revision_number: revision.number, dependency_overlay: revision.dependency_overlay&.descriptor)
  end
end
