# frozen_string_literal: true
require "rails_helper"

RSpec.describe ProjectRevision, type: :model do
  it "rejects mutation and deletion of saved source revisions" do
    project = ProjectWorkspace.create!(name: "Immutable", starter: "fixture")
    revision = project.head_revision
    expect { revision.update!(number: 99) }.to raise_error(ActiveRecord::ReadOnlyRecord)
    expect { revision.destroy! }.to raise_error(ActiveRecord::ReadOnlyRecord)
    expect(project.head_revision.source).not_to eq("")
  end
end
