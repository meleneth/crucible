# frozen_string_literal: true

# Also populate a fresh database initialized from the schema (which skips
# the one-time reset migration). Never delete or replace projects on db:seed.
unless Project.exists?
  ProjectWorkspace.create!(name: "Rovlem skill progression", starter: "skills")
end

ProjectWorkspace.seed_native_imports!
