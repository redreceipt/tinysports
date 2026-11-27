#!/usr/bin/env bash
set -euo pipefail

# Keep PR validation and TestFlight archives on the same toolchain.
developer_dir=/Applications/Xcode_27.1.app/Contents/Developer
sudo xcode-select --switch "$developer_dir"
xcodebuild -version
for sdk in iphoneos watchos; do
  version="$(xcrun --sdk "$sdk" --show-sdk-version)"
  echo "$sdk SDK: $version"
  if [[ "${version%%.*}" != 27 ]]; then
    echo "::error::Expected SDK major version 27 for $sdk, got $version"
    exit 1
  fi
done
