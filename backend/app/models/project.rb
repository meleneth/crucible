# frozen_string_literal: true

class Project < ApplicationRecord
  has_many :revisions, class_name: "ProjectRevision", inverse_of: :project,
    dependent: :restrict_with_exception

  validates :name, presence: true, length: {maximum: 120}
  validates :lab, inclusion: {in: %w[rovlem_progression]}

  def head_revision
    # Never reuse a cached head when comparing a writer's expected revision.
    ProjectRevision.uncached do
      revisions.order(number: :desc).first!
    end
  end
end
