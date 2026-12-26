# frozen_string_literal: true

class SeedNativeDesignImports < ActiveRecord::Migration[8.1]
  def up
    ProjectWorkspace.seed_native_imports!
  end

  def down
    # Imported projects may have authored revisions by now. Never delete them.
    raise ActiveRecord::IrreversibleMigration, "Native design projects may contain authored revisions"
  end
end
