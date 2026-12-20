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
    engine = WorkbenchPreview.new
    candidate = case starter
    when "fixture" then engine.initial
    when "empty" then engine.preview(source: "", seeds: [])
    else raise Crucible::Invalid, "Choose a starter dataset"
    end
    Project.transaction do
      project = Project.create!(name: name, lab: "rovlem_progression")
      append!(project, 1, candidate)
      project
    end
  end

  def self.append!(project, number, candidate)
    project.revisions.create!(number: number, source: candidate.fetch(:source),
      source_digest: candidate.fetch(:revision), seeds: normalize_seeds(candidate.fetch(:seeds)))
  end

  def self.normalize_seeds(seeds)
    seeds.map { |key| key.map(&:to_s) }
  end

  def initialize(project)
    raise Crucible::Invalid, "Unsupported project lab" unless project.lab == "rovlem_progression"
    @project = project
    @engine = WorkbenchPreview.new
  end

  def load
    revision = @project.head_revision
    envelope(revision, validated_candidate(revision))
  end

  # Draft previews are disposable and never append a revision.
  def preview(source:, seeds:, expected_revision_id:)
    base = @project.head_revision
    check_head!(base, expected_revision_id)
    @engine.preview(source: source, seeds: seeds).merge(base_revision_id: base.id)
  end

  def save(source:, seeds:, expected_revision_id:)
    check_head!(@project.head_revision, expected_revision_id)
    candidate = @engine.preview(source: source, seeds: seeds)
    commit(candidate, expected_revision_id)
  end

  def edit(operation:, source_revision:, expected_revision_id:)
    base = @project.head_revision
    check_head!(base, expected_revision_id)
    raise Crucible::Invalid, "Stored source or revision digest mismatch" unless source_revision == base.source_digest
    candidate = @engine.edit(source: base.source, seeds: base.seeds,
      revision: source_revision, operation: operation)
    commit(candidate, expected_revision_id)
  end

  def restore(revision_id:, expected_revision_id:)
    check_head!(@project.head_revision, expected_revision_id)
    selected = @project.revisions.find(revision_id)
    candidate = validated_candidate(selected)
    commit(candidate, expected_revision_id)
  end

  private

  def validated_candidate(revision)
    candidate = @engine.preview(source: revision.source, seeds: revision.seeds)
    unless candidate.fetch(:revision) == revision.source_digest
      raise Crucible::Invalid, "Stored source digest mismatch"
    end
    candidate
  end

  def check_head!(current, expected)
    raise Conflict.new(current) unless expected.is_a?(String) && expected == current.id
  end

  def commit(candidate, expected)
    @project.with_lock do
      current = @project.head_revision
      check_head!(current, expected)
      # Compare bytes as well as digest; seed-only edits are real revisions.
      seeds = self.class.normalize_seeds(candidate.fetch(:seeds))
      if current.source == candidate.fetch(:source) && current.seeds == seeds
        envelope(current, candidate)
      else
        revision = self.class.append!(@project, current.number + 1, candidate)
        @project.touch
        envelope(revision, candidate)
      end
    end
  end

  def envelope(revision, candidate)
    candidate.merge(project_id: @project.id, revision_id: revision.id, revision_number: revision.number)
  end
end
