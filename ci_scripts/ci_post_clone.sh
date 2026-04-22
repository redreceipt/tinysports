#!/bin/sh
set -eu

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname "$0")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
cd "$REPO_ROOT"

if [ -z "${CI_BUILD_NUMBER:-}" ]; then
  exit 0
fi

echo "Setting CURRENT_PROJECT_VERSION to ${CI_BUILD_NUMBER}"
xcrun agvtool new-version -all "${CI_BUILD_NUMBER}"
