# frozen_string_literal: true

class UpgradeNativeNavigation < ActiveRecord::Migration[8.1]
  PREVIOUS = {
    "abstract_motifs" => "24762e32e0b15cfd767847ac54762e6da48d067b975dbd4d22ef54fb3357ae84",
    "fairlanes_content" => "cdd49243c96c50196c08ff3230da417f5ed5bb0f38833c619823e29baf73c650",
    "fairlanes_story" => "b5aec3f9c2998d2ff757f485d0eb67a73ccdd686d01e2c7d572c55f6907b2889",
    "vectorburn_level" => "26dc1c62d81f0f5610dc409a630bbede44ec9cc7e9cffea33f65715e20a1cbe9",
    "vectorburn_weapons" => "e3e38cd3f05c7bce6e29966b01c634958dd8be089adb259360910875e59ed07d"
  }.freeze

  def up
    Project.where(lab: PREVIOUS.keys).find_each do |project|
      head = project.head_revision
      next unless head.meta_digest == PREVIOUS.fetch(project.lab)

      begin
        ProjectWorkspace.new(project).save(source: head.source, seeds: head.seeds,
          expected_revision_id: head.id, meta_source: Crucible::Labs.native_import(project.lab).fetch(:meta_source))
      rescue Crucible::Invalid, ProjectWorkspace::Conflict => error
        say "Preserved native project #{project.id}; navigation upgrade requires review: #{error.message}"
      end
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Native project history must not be deleted"
  end
end
