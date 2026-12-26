# frozen_string_literal: true

class UpgradeNativeDesignAffordances < ActiveRecord::Migration[8.1]
  # Only replace the exact previously shipped Meta-DSL, never a customized contract.
  PREVIOUS = {
    "fairlanes_content" => "2d946195b3ccb129da5c6c30a580dfd5b307841608a6845ca6cbb79a14c57092",
    "fairlanes_story" => "cc342c8b631c110477c55effc8ae0fd07f51713a970651358b5be5526b51cd7e",
    "vectorburn_level" => "159841d578dc0e90fbc1e5fa94583a8e2ea241b6c3ad0eda7993142012106bf9",
    "vectorburn_weapons" => "745f37bbc4d22702b6f26b9f2a96205cadddfdaa49a3ed175ca9fe988c232690"
  }.freeze

  def up
    Project.where(lab: PREVIOUS.keys).find_each do |project|
      head = project.head_revision
      next unless head.meta_digest == PREVIOUS.fetch(project.lab)
      begin
        ProjectWorkspace.new(project).save(source: head.source, seeds: head.seeds,
          expected_revision_id: head.id, meta_source: Crucible::Labs.native_import(project.lab).fetch(:meta_source))
      rescue Crucible::Invalid, ProjectWorkspace::Conflict => error
        say "Preserved native project #{project.id}; contract upgrade requires review: #{error.message}"
      end
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Native project history must not be deleted"
  end
end
