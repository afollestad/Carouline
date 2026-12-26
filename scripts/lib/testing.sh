# shellcheck shell=bash
# Shared by setup.sh, test.sh and snapshots.sh, which source it after `cd`-ing to the repo root.

# Snapshot baselines only hold on the device and the iOS they were recorded on, and fail anywhere
# else, so each suite runs only on its own device. Matches `SnapshotDevice`.
snapshot_phone_device="iPhone 18 Pro"
snapshot_wide_device="iPad mini (A17 Pro)"
# Change it and `SnapshotDevice.iOSVersion` together, only while recording every baseline again, and
# to one CI's runners have too.
snapshot_ios_version="27.2"
snapshot_suites=(CaroulineTests/SnapshotTests CaroulineTests/WideSnapshotTests)

# Prints the device a snapshot test identifier runs on, or nothing for any other identifier.
snapshot_device() {
  case "$1" in
    CaroulineTests/SnapshotTests|CaroulineTests/SnapshotTests/*)
      echo "$snapshot_phone_device"
      ;;
    CaroulineTests/WideSnapshotTests|CaroulineTests/WideSnapshotTests/*)
      echo "$snapshot_wide_device"
      ;;
  esac
}

# Names the simulator a snapshot suite's device `$1` is tested on. It's this project's own, since
# another's tests running on a shared one at the same time would cover these tests' screens.
snapshot_simulator_name() {
  echo "Carouline Test $1"
}

# Prints the UDID of the simulator to test `$1`, a name or UDID, on: a snapshot suite's device on the
# baselines' iOS, or any other on the newest iOS that has it. Fails, saying why, without one. Needs
# simulators.sh.
test_simulator() {
  local device=$1
  local version=""
  if [ "$device" = "$snapshot_phone_device" ] || [ "$device" = "$snapshot_wide_device" ]; then
    device=$(snapshot_simulator_name "$device")
    version=$snapshot_ios_version
  fi
  local found
  found=$(find_simulator "$device" "$version") || return 1
  if [ -z "$found" ]; then
    if [ -n "$version" ]; then
      echo "error: no '$device' simulator on iOS $version, which the snapshot baselines need. Run ./scripts/setup.sh to create it." >&2
    else
      echo "error: no available simulator named '$device'. Set SIMULATOR to another." >&2
    fi
    return 1
  fi
  echo "${found%%$'\t'*}"
}

# Failed snapshot comparisons write the new image here, and a run's images replace the last
# run's, so they always describe its failures. A custom SNAPSHOT_ARTIFACTS is left alone.
# The simulator doesn't inherit this shell's environment; xcodebuild forwards `TEST_RUNNER_`
# variables with the prefix stripped. The path is absolute, since the test host resolves a
# relative one against its own directory.
prepare_snapshot_artifacts() {
  local default_artifacts="$PWD/.build/snapshot-failures"
  local artifacts=${SNAPSHOT_ARTIFACTS:-$default_artifacts}
  if [ "$artifacts" = "$default_artifacts" ]; then
    rm -rf "$artifacts"
  fi
  mkdir -p "$artifacts"
  TEST_RUNNER_SNAPSHOT_ARTIFACTS=$(cd "$artifacts" && pwd)
  export TEST_RUNNER_SNAPSHOT_ARTIFACTS
}

# A simulator whose SpringBoard crashes as it boots, as one does on every boot once its wallpaper
# state goes bad, leaves the test host without a window scene, and every snapshot then fails
# with "Snapshots need the host app's window scene". Names the crash reports for simulator
# `$2`, a UDID, of device `$1`, since `$3`, in seconds since the epoch, and the erase that clears it.
warn_about_springboard_crashes() {
  local device=$1
  local udid=$2
  local since=$3
  local reports
  # A date string, since macOS's `find` reads no `@` epoch.
  reports=$(find "$HOME/Library/Logs/DiagnosticReports" -name 'SpringBoard-*.ips' \
    -newermt "$(date -r "$since" '+%Y-%m-%d %H:%M:%S')" -exec grep -l "SimDevice.$udid" {} + 2>/dev/null || true)
  if [ -n "$reports" ]; then
    echo "warning: SpringBoard crashed on $device simulator $udid during this run, so its results can't be trusted:" >&2
    echo "$reports" >&2
    echo "Run again. If it keeps crashing, erase the simulator: xcrun simctl erase $udid" >&2
  fi
}

# Prints the path of the result bundle of the run called `$1`.
results_path() {
  echo "$PWD/.build/test-results/$1.xcresult"
}

# Clears the last results of the run called `$1`, since xcodebuild refuses a path that exists.
clear_results() {
  rm -rf "$(results_path "$1")"
  mkdir -p "$PWD/.build/test-results"
}

# xcodebuild exits 0 when an identifier matches nothing or a test is skipped, which would
# read as a pass. Checks the run called `$1`: its log for Swift Testing's own lines on skipped
# tests, which xcodebuild prints with parallel testing off, and its results for each
# `-only-testing:` flag after `$1`, whatever else ran beside it. Needs logs.sh.
require_every_test_ran() {
  local raw_log bundle
  raw_log=$(log_path "$1")
  bundle=$(results_path "$1")
  shift
  if grep -Eq "^➜ Test .+ skipped" "$raw_log"; then
    echo "error: some tests were skipped:" >&2
    grep -E "^➜ Test .+ skipped" "$raw_log" >&2
    exit 1
  fi
  # From the URLs, since `nodeIdentifier` leaves out the bundle. A parameterized test's cases end
  # in `?args=`.
  local ran
  ran=$(xcrun xcresulttool get test-results tests --path "$bundle" --compact |
    jq -r '.. | .nodeIdentifierURL? // empty | sub("^test://com\\.apple\\.xcode/[^/]+/"; "") | sub("\\?.*"; "")')
  local flag
  local missing=()
  for flag in "$@"; do
    if [[ $flag == -only-testing:* ]] && ! grep -Fxq -- "${flag#-only-testing:}" <<<"$ran"; then
      missing+=("${flag#-only-testing:}")
    fi
  done
  if [ "${#missing[@]}" -gt 0 ]; then
    echo "error: these matched no tests. A test's identifier ends in its parentheses, such as 'CaroulineTests/SlideTests/name()'." >&2
    printf '  %s\n' "${missing[@]}" >&2
    exit 1
  fi
}
