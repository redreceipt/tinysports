# Run with: ruby ci_scripts/check_signing.rb
require "yaml"

root = File.expand_path("..", __dir__)
project = YAML.load_file("#{root}/project.yml")
["TinySports", "TinySports Watch", "TinySports Complications"].each do |target|
  settings = project.fetch("targets").fetch(target).fetch("settings")
  debug = settings.fetch("base").merge(settings.fetch("configs").fetch("Debug"))
  release = settings.fetch("base").merge(settings.fetch("configs").fetch("Release"))
  raise "Debug must stay automatic" unless debug.fetch("CODE_SIGN_STYLE") == "Automatic"
  raise "Release must use manual distribution signing" unless
    release.fetch("CODE_SIGN_STYLE") == "Manual" && release.fetch("CODE_SIGN_IDENTITY") == "Apple Distribution"
  expected = "match AppStore #{release.fetch('PRODUCT_BUNDLE_IDENTIFIER')}"
  raise "Release profile mismatch" unless release.fetch("PROVISIONING_PROFILE_SPECIFIER") == expected
end

workflow = YAML.load_file("#{root}/.github/workflows/testflight.yml")
concurrency = workflow.fetch("concurrency")
raise "Pushes must queue, not cancel" unless concurrency.fetch("queue") == "max" && !concurrency.fetch("cancel-in-progress")
steps = workflow.fetch("jobs").fetch("upload").fetch("steps")
build = steps.find { |step| step["name"] == "Build and upload" }
raise "Build must use the read-only deploy key" unless
  build.fetch("env").fetch("MATCH_GIT_PRIVATE_KEY") == '${{ secrets.MATCH_GIT_PRIVATE_KEY }}'
initialize = steps.find { |step| step["name"] == "Initialize or renew signing" }
raise "Writable match must be explicitly dispatched" unless
  initialize.fetch("if") == "github.event_name == 'workflow_dispatch' && inputs.initialize_signing && !inputs.promotion_check"
puts "Signing configuration OK"
