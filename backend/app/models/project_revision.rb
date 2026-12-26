# frozen_string_literal: true

require "digest"

class ProjectRevision < ApplicationRecord
  belongs_to :project, inverse_of: :revisions
  belongs_to :dependency_overlay, optional: true
  validates :number, numericality: {only_integer: true, greater_than: 0}
  validates :source_digest, format: {with: /\A[0-9a-f]{64}\z/}
  validates :meta_digest, format: {with: /\A[0-9a-f]{64}\z/}
  validate :meta_matches_digest
  validate :source_matches_digest
  validate :seed_identities

  # Normal Active Record writes are append-only. No update/delete API.
  def readonly?
    persisted? || super
  end

  private

  def meta_matches_digest
    unless meta_source.is_a?(String) && Digest::SHA256.hexdigest(meta_source) == meta_digest
      errors.add(:meta_source, "does not match its digest")
    end
  end

  def source_matches_digest
    unless source.is_a?(String) && Digest::SHA256.hexdigest(source) == source_digest
      errors.add(:source, "does not match its digest")
    end
  end

  def seed_identities
    unless seeds.is_a?(Array) && seeds.all? { |id| id.is_a?(Array) && id.size == 2 && id.all? { |part| part.is_a?(String) } }
      errors.add(:seeds, "must be typed record identities")
    end
  end
end
