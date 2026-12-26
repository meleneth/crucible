# frozen_string_literal: true

class CreateDependencyOverlays < ActiveRecord::Migration[8.1]
  def change
    create_table :dependency_overlays, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.string :digest, null: false
      t.string :ruby_version, null: false
      t.jsonb :manifest, null: false
      t.jsonb :resolved, null: false
      t.text :lockfile, null: false
      t.binary :artifact, null: false
      t.timestamps
    end
    add_index :dependency_overlays, :digest, unique: true
    add_reference :project_revisions, :dependency_overlay, type: :uuid, foreign_key: true
  end
end
