# frozen_string_literal: true

class SeedAbstractMotifs < ActiveRecord::Migration[8.1]
  def up
    starter = "abstract_motifs"
    return if Project.exists?(lab: starter)
    ProjectWorkspace.create!(name: Crucible::Labs::NATIVE_IMPORTS.fetch(starter).fetch(:name), starter: starter)
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Imported projects may contain authored revisions"
  end
end
