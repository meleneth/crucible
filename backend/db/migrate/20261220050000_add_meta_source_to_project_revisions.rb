class AddMetaSourceToProjectRevisions < ActiveRecord::Migration[8.1]
  def change
    # Development projects from the pre-contract schema are not supported.
    # Existing early workbenches can be reset with db:reset; do not invent a
    # contract for historical source.
    add_column :project_revisions, :meta_source, :text, null: false
    add_column :project_revisions, :meta_digest, :string, limit: 64, null: false
    add_check_constraint :project_revisions, "char_length(meta_digest) = 64", name: "project_revision_meta_digest_length"
  end
end
