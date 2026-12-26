#!/bin/bash
set -euo pipefail

# Homebrew tools such as xcsift and swiftlint can be missing from PATH in git hooks and GUI-launched shells.
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

repo_root=$(git rev-parse --show-toplevel)
cd "$repo_root"

# shellcheck source=lib/testing.sh
source "$repo_root/scripts/lib/testing.sh"
# shellcheck source=lib/screenshots.sh
source "$repo_root/scripts/lib/screenshots.sh"

if ! command -v brew >/dev/null 2>&1; then
  echo "error: Homebrew is required. Install it from https://brew.sh/ and rerun this script." >&2
  exit 1
fi

install_brew_formula() {
  formula=$1
  if brew list --formula "$formula" >/dev/null 2>&1; then
    echo "$formula already installed"
  else
    brew install "$formula"
  fi
}

install_brew_formula xcsift
install_brew_formula swiftlint
# CI drives no simulator by hand and takes no screenshots, so it doesn't run these third parties' code.
if [ -z "${CI:-}" ]; then
  # Taps, drags and reads the simulator's accessibility tree without the host's cursor.
  install_brew_formula cameroncooke/axe/axe
  # Folds, unfolds and rotates the iPhone Duo simulator, which simctl can't, for screenshots.sh.
  install_brew_formula skarol/tap/duoctl
else
  echo "Skipping axe, duoctl and the simulators for screenshots, since CI is set"
fi

"$repo_root/scripts/install-git-hooks.sh" || echo "warning: no pre-commit hook was installed, for the reason above." >&2

# Prints the newest available iOS simulator runtime that can run a device type, or any iOS runtime
# when no type is given, and only iOS `$2` when that is, or nothing.
newest_ios_runtime() {
  xcrun simctl list runtimes available --json |
    jq -r --arg type "${1:-}" --arg version "${2:-}" '[.runtimes[] | select(.platform == "iOS" and ($type == "" or any((.supportedDeviceTypes // [])[]; .identifier == $type)) and ($version == "" or .version == $version or (.version | startswith($version + "."))))] | sort_by(.version | split(".") | map(tonumber)) | last | .identifier // empty'
}

if [ -z "$(newest_ios_runtime)" ]; then
  echo "error: no iOS simulator runtime is installed. Install one with 'xcodebuild -downloadPlatform iOS' and rerun this script." >&2
  exit 1
fi

# Creates a simulator of device `$1`, called `$3` or else the device's name, unless one is there, since
# the run, test, snapshot and screenshot scripts find theirs by name and fail without them. It goes
# on iOS `$2`, or else on the newest runtime that can run the device. That isn't always the newest
# iOS: iPhone Duo has runtimes of its own, which run nothing else.
create_simulator() {
  local device=$1
  local version=${2:-}
  local name=${3:-$device}
  local device_type runtime
  device_type=$(xcrun simctl list devicetypes --json |
    jq -r --arg name "$device" 'first(.devicetypes[] | select(.name == $name) | .identifier) // empty')
  if [ -z "$device_type" ]; then
    echo "error: this Xcode has no '$device' simulator. Update Xcode and rerun this script." >&2
    exit 1
  fi
  runtime=$(newest_ios_runtime "$device_type" "$version")
  if [ -z "$runtime" ] && [ -n "$version" ]; then
    echo "warning: skipping the $name simulator, since the iOS $version runtime its tests need isn't installed. Install it with 'xcodebuild -downloadPlatform iOS -buildVersion $version' and rerun this script." >&2
    return
  fi
  if [ -z "$runtime" ]; then
    # A Mac can have a device type without a runtime that runs it, like iPhone Duo without
    # its own runtime, and only the scripts that use the device need it.
    echo "warning: skipping the $name simulator, since no installed iOS runtime can run it. Update Xcode and rerun this script to create it." >&2
    return
  fi
  if xcrun simctl list devices available --json |
    jq -e --arg runtime "$runtime" --arg name "$name" '(.devices[$runtime] // []) | any(.name == $name)' >/dev/null; then
    echo "$name simulator already exists${version:+ on iOS $version}"
    return
  fi
  xcrun simctl create "$name" "$device_type" "$runtime" >/dev/null
  echo "Created $name simulator${version:+ on iOS $version}"
}

for device in "$snapshot_phone_device" "$snapshot_wide_device"; do
  create_simulator "$device" "$snapshot_ios_version" "$(snapshot_simulator_name "$device")"
done
if [ -z "${CI:-}" ]; then
  for device in "${screenshot_devices[@]}"; do
    create_simulator "$device"
  done
fi

echo "Setup complete. Next steps:"
echo "  1. Build with ./scripts/build.sh"
echo "  2. Build and run on a connected device or the simulator with ./scripts/run.sh -b"
echo "  3. Test with ./scripts/test.sh"
echo "  4. Verify snapshots with ./scripts/snapshots.sh verify"
echo "  5. Lint with ./scripts/lint.sh"
