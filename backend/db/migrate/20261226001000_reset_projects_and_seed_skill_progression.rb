# frozen_string_literal: true

class ResetProjectsAndSeedSkillProgression < ActiveRecord::Migration[8.1]
  def up
    # Intentional one-time destructive reset of experimental project data.
    # PostgreSQL runs this migration in a transaction: if validation or seeding
    # fails, the deletes roll back too. Delete revisions before their parents.
    ProjectRevision.delete_all
    Project.delete_all
    ProjectWorkspace.create!(name: "Rovlem skill progression", starter: "skills")
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Previous projects and revision history were deleted"
  end
end
