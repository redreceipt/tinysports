# frozen_string_literal: true

# Pure TestFlight build selection for the `promote` lane.
# No network calls: the lane maps Spaceship builds to plain hashes and
# delegates the choice/validation here so it stays unit-testable.
#
# Each build is a Hash with:
#   :version          - marketing/train version, e.g. "0.3.1"
#   :build_number     - build number string, e.g. "9"
#   :processing_state - "VALID", "PROCESSING", "FAILED", or "INVALID"
#   :expired          - boolean
#
# Returns { version:, build_number: } or raises RuntimeError with an
# actionable message. ponytail: highest-train heuristic, pin inputs when exact.

def select_promote_build(builds, pinned_version: nil, pinned_build: nil)
  pinned_version = nil if pinned_version.to_s.strip.empty?
  pinned_build = nil if pinned_build.to_s.strip.empty?

  raise "No TestFlight builds found for this app. Upload a build first, then retry." if builds.empty?

  if pinned_build
    pool = pinned_version ? builds.select { |b| b[:version].to_s == pinned_version } : builds
    match = pool.find { |b| b[:build_number].to_s == pinned_build }
    raise "Build #{pinned_build} not found#{pinned_version ? " for version #{pinned_version}" : ""}. Check the version/build in TestFlight and retry." if match.nil?
    raise "Build #{match[:version]} (#{match[:build_number]}) is not processed yet (#{match[:processing_state]}). Wait for processing to finish, then retry." unless match[:processing_state] == "VALID"
    raise "Build #{match[:version]} (#{match[:build_number]}) is expired and cannot be submitted. Upload a new build, then retry." if match[:expired]

    return { version: match[:version].to_s, build_number: match[:build_number].to_s }
  end

  pool = pinned_version ? builds.select { |b| b[:version].to_s == pinned_version } : builds
  if pinned_version && pool.empty?
    raise "No TestFlight builds found for version #{pinned_version}. Check the version in TestFlight and retry."
  end
  eligible = pool.select { |b| b[:processing_state] == "VALID" && !b[:expired] }
  if eligible.empty?
    raise "No eligible TestFlight builds#{pinned_version ? " for version #{pinned_version}" : ""}: all are still processing, failed, or expired. Upload a new build, then retry."
  end

  # "Current" = newest train, then highest build number within it.
  target_version = eligible.map { |b| b[:version].to_s }.max_by { |v| Gem::Version.new(v) }
  best = eligible.select { |b| b[:version].to_s == target_version }.max_by { |b| Gem::Version.new(b[:build_number].to_s) }
  { version: target_version, build_number: best[:build_number].to_s }
end
