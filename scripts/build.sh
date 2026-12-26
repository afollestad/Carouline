#!/bin/bash
set -euo pipefail

# Homebrew tools such as xcsift and swiftlint can be missing from PATH in git hooks and GUI-launched shells.
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

repo_root=$(git rev-parse --show-toplevel)
cd "$repo_root"

# shellcheck source=lib/logs.sh
source "$repo_root/scripts/lib/logs.sh"

# `--device <udid>` builds for that iPhone or iPad, and lets automatic signing register it and
# renew its profile.
destination='generic/platform=iOS Simulator'
signing_args=()
run=build-simulator
if [ "${1:-}" = "--device" ]; then
  destination="id=${2:?--device needs a device UDID}"
  signing_args=(-allowProvisioningUpdates)
  run=build-device
  shift 2
fi

# macOS ships bash 3.2, where `set -u` treats an empty array as unbound, so expand it only when set.
status=0
run_logged "$run" xcodebuild \
  -project Carouline.xcodeproj \
  -scheme Carouline \
  -destination "$destination" \
  -derivedDataPath .build/xcode \
  ${signing_args[@]+"${signing_args[@]}"} \
  build \
  "$@" || status=$?
if [ "$status" -ne 0 ]; then
  print_failure "$run"
  exit "$status"
fi
