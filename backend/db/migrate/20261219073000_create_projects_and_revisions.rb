class CreateProjectsAndRevisions < ActiveRecord::Migration[8.1]
  def change
    create_table :projects, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.string :name, null: false, limit: 120
      t.string :lab, null: false, limit: 64
      t.timestamps
    end

    create_table :project_revisions, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :project, type: :uuid, null: false, foreign_key: true
      t.integer :number, null: false
      t.text :source, null: false
      t.string :source_digest, null: false, limit: 64
      t.jsonb :seeds, null: false, default: []
      t.datetime :created_at, null: false
    end
    add_index :project_revisions, [:project_id, :number], unique: true
    add_check_constraint :project_revisions, "number > 0", name: "project_revision_positive_number"
    add_check_constraint :project_revisions, "char_length(source_digest) = 64", name: "project_revision_digest_length"
    add_check_constraint :project_revisions, "jsonb_typeof(seeds) = 'array'", name: "project_revision_seeds_array"
  end
end
