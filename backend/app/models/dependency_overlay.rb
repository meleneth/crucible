# frozen_string_literal: true

require "digest"

class DependencyOverlay < ApplicationRecord
  validates :digest, format: {with: /\A[0-9a-f]{64}\z/}, uniqueness: true
  validates :ruby_version, :manifest, :resolved, :lockfile, :artifact, presence: true
  validate :verify_digest

  def readonly? = persisted? || super

  def descriptor
    {digest: digest, ruby: ruby_version, manifest: manifest, resolved: resolved}
  end

  private

  def verify_digest
    errors.add(:artifact, "does not match its digest") unless artifact && Digest::SHA256.hexdigest(artifact) == digest
  end
end
