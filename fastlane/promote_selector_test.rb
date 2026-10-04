# frozen_string_literal: true

# Runnable check for promote build selection: `ruby fastlane/promote_selector_test.rb`
require_relative "promote_selector"

$failures = 0
def check(name, actual, expected)
  if actual == expected
    puts "ok: #{name}"
  else
    $failures += 1
    puts "FAIL: #{name}\n  expected: #{expected.inspect}\n  actual:   #{actual.inspect}"
  end
end

def check_raises(name, needle, &blk)
  blk.call
  $failures += 1
  puts "FAIL: #{name} (no error raised)"
rescue RuntimeError => e
  if e.message.include?(needle)
    puts "ok: #{name}"
  else
    $failures += 1
    puts "FAIL: #{name}\n  wanted message including: #{needle.inspect}\n  actual: #{e.message.inspect}"
  end
end

builds = [
  { version: "0.3.0", build_number: "7", processing_state: "VALID", expired: true },
  { version: "0.3.1", build_number: "8", processing_state: "VALID", expired: false },
  { version: "0.3.1", build_number: "9", processing_state: "VALID", expired: false },
  { version: "0.4.0", build_number: "10", processing_state: "PROCESSING", expired: false },
  { version: "0.2.9", build_number: "99", processing_state: "VALID", expired: false }
]

check("current = newest eligible train, highest build",
  select_promote_build(builds), { version: "0.3.1", build_number: "9" })
check("pinned version respected",
  select_promote_build(builds, pinned_version: "0.2.9"), { version: "0.2.9", build_number: "99" })
check("pinned build without version infers train",
  select_promote_build(builds, pinned_build: "8"), { version: "0.3.1", build_number: "8" })
check_raises("pinned build on wrong train fails", "not found") do
  select_promote_build(builds, pinned_version: "0.3.1", pinned_build: "99")
end
check_raises("pinned processing build fails", "not processed yet") do
  select_promote_build(builds, pinned_build: "10")
end
check_raises("pinned expired build fails", "expired") do
  select_promote_build(builds, pinned_build: "7")
end
check_raises("unknown version fails", "No TestFlight builds found for version") do
  select_promote_build(builds, pinned_version: "9.9.9")
end
check_raises("version with only processing builds fails", "No eligible") do
  select_promote_build(builds, pinned_version: "0.4.0")
end
check_raises("empty list fails", "No TestFlight builds found") do
  select_promote_build([])
end

check("dotted build numbers sort numerically",
  select_promote_build([
    { version: "0.3.1", build_number: "9.2", processing_state: "VALID", expired: false },
    { version: "0.3.1", build_number: "9.10", processing_state: "VALID", expired: false }
  ]), { version: "0.3.1", build_number: "9.10" })

if $failures.zero?
  puts "pass: all promote_selector checks passed"
else
  puts "FAIL: #{$failures} check(s) failed"
  exit 1
end
