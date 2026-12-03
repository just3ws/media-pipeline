# frozen_string_literal: true

Gem::Specification.new do |spec|
  spec.name        = "ztranscribe"
  spec.version     = "0.1.0"
  spec.authors     = ["Mike Hall"]
  spec.email       = ["mike@just3ws.com"]
  spec.summary     = "Decoupled Rails Engine for the ztranscribe transcription pipeline UI and API"
  spec.license     = "MIT"

  spec.files = Dir["{app,config,lib}/**/*", "Rakefile"]
  spec.add_dependency "rails", ">= 8.0"
end
