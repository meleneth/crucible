# frozen_string_literal: true

require "bundler"
require "json"

Dir.chdir(File.expand_path("..", __dir__)) do
  lock = Bundler::LockfileParser.new(File.read("Gemfile.lock"))
  prism = lock.specs.find { |spec| spec.name == "prism" && spec.platform == "ruby" }
  abort "Missing source Prism version in Gemfile.lock" unless prism

  ruby = File.read(".ruby-version").strip.delete_prefix("ruby-")
  bridge = JSON.parse(File.read("frontend/package.json")).fetch("dependencies").fetch("@ruby/wasm-wasi")
  versions = [ruby, prism.version.to_s, bridge]
  abort "Expected exact Ruby, Prism and bridge versions" unless versions.all? { |v| /\A\d+\.\d+\.\d+\z/.match?(v) }
  puts versions.join(" ")
end
