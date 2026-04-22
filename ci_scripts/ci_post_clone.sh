#!/bin/sh
set -eu

if [ -z "${CI_BUILD_NUMBER:-}" ]; then
  exit 0
fi

echo "Setting CURRENT_PROJECT_VERSION to ${CI_BUILD_NUMBER}"
xcrun agvtool new-version -all "${CI_BUILD_NUMBER}"
