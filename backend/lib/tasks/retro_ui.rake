# frozen_string_literal: true

require "json"
require "pathname"

namespace :retro_ui do
  desc "Expose the installed RetroUI theme and component sources to Tailwind"
  task :tailwind_source do
    gem_root = Pathname.new(Gem.loaded_specs.fetch("retroui-rails").full_gem_path)
    target = Rails.root.join("app/assets/tailwind/retro_ui/generated.css")
    components = gem_root.join("app/components/retro_ui/rails")
    theme = gem_root.join("app/assets/stylesheets/retro_ui/rails/theme.css")
    source = "@source #{JSON.generate(components.to_s)};\n\n#{theme.read}"
    target.write(source) unless target.exist? && target.read == source
  end
end

# Both development watch and production assets:precompile use these tasks.
Rake::Task.define_task("tailwindcss:build" => "retro_ui:tailwind_source")
Rake::Task.define_task("tailwindcss:watch" => "retro_ui:tailwind_source")
