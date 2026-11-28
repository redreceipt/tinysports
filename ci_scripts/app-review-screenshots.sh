#!/bin/bash
set -Eeuo pipefail
stage=initialize
trap 'rc=$?; echo "::error::Screenshot stage $stage failed (exit $rc)"; exit "$rc"' ERR

stage=build

xcodebuild build -scheme TinySports -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath "$RUNNER_TEMP/store-build" \
  CODE_SIGNING_ALLOWED=NO

app="$RUNNER_TEMP/store-build/Build/Products/Debug-iphonesimulator/TinySports.app"
test -x "$app/TinySports"
mkdir -p fastlane/screenshots/en-US
xcrun simctl list devices available -j > "$RUNNER_TEMP/store-devices.json"

capture() {
  local model="$1" file="$2" width="$3" height="$4" udid
  stage="find $model"
  udid="$(ruby -rjson -e 'matches=JSON.parse(File.read(ARGV[0]))["devices"].values.flatten.select { |d| d["isAvailable"] && d["name"] == ARGV[1] }; abort("No simulator for #{ARGV[1]}") if matches.empty?; puts matches.last["udid"]' "$RUNNER_TEMP/store-devices.json" "$model")"
  stage="boot $model"
  xcrun simctl boot "$udid" || true
  xcrun simctl bootstatus "$udid" -b
  stage="appearance $model"
  xcrun simctl status_bar "$udid" override --time '9:41' --dataNetwork wifi --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState unplugged --batteryLevel 100 || true
  xcrun simctl ui "$udid" appearance dark || true
  stage="install $model"
  xcrun simctl install "$udid" "$app"
  stage="launch $model"
  SIMCTL_CHILD_TINYSPORTS_SCREENSHOTS=1 xcrun simctl launch "$udid" com.redreceipt.tinysports
  sleep 5
  stage="capture $model"
  xcrun simctl io "$udid" screenshot "$file"
  stage="validate $model"
  actual="$(sips -g pixelWidth -g pixelHeight "$file" | awk '/pixelWidth|pixelHeight/ {print $2}' | paste -sd x -)"
  test "$actual" = "$width"x"$height"
  test "$(wc -c < "$file")" -gt 50000
  xcrun simctl shutdown "$udid" || true
}

capture "iPhone 16 Pro Max" fastlane/screenshots/en-US/IPHONE_67-01-live.png 1320 2868
capture "iPad Pro 13-inch (M4)" fastlane/screenshots/en-US/IPAD_PRO_3GEN_129-01-live.png 2064 2752
