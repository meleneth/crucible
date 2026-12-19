# frozen_string_literal: true

Gem::Specification.new do |spec|
  spec.name = "crucible"
  spec.version = "0.1.0"
  spec.authors = ["Mobilis"]
  spec.summary = "Shared crucible code for the generated services"
  spec.files = Dir["lib/**/*"]
  spec.require_paths = ["lib"]
  spec.add_dependency "prism", ">= 1.7", "< 3"
end
