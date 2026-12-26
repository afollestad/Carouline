#!/bin/bash
set -euo pipefail

# Homebrew tools such as xcsift and swiftlint can be missing from PATH in git hooks and GUI-launched shells.
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

usage() {
  cat <<'USAGE'
Usage: ./scripts/snapshots.sh [--no-xcsift] <verify|record> [test_identifier ...]

Each suite runs on its own device: `CaroulineTests/SnapshotTests` on iPhone 18 Pro, and
`CaroulineTests/WideSnapshotTests` on iPad mini (A17 Pro). Defaults to both suites when no
test identifiers are provided.
Failed comparisons write the new image to `.build/snapshot-failures` (override with SNAPSHOT_ARTIFACTS).

Examples:
  ./scripts/snapshots.sh verify
  ./scripts/snapshots.sh verify 'CaroulineTests/SnapshotTests/emptyProjects()'
  ./scripts/snapshots.sh record
  ./scripts/snapshots.sh record 'CaroulineTests/WideSnapshotTests/emptyProjects()'
USAGE
}

repo_root=$(git rev-parse --show-toplevel)
cd "$repo_root"

use_xcsift=true
if [ "${1:-}" = "--no-xcsift" ]; then
  use_xcsift=false
  shift
fi

if [ "$#" -lt 1 ]; then
  usage >&2
  exit 1
fi

mode=$1
shift

case "$mode" in
  verify|record)
    ;;
  *)
    usage >&2
    exit 1
    ;;
esac

# shellcheck source=lib/logs.sh
source "$repo_root/scripts/lib/logs.sh"
# shellcheck source=lib/simulators.sh
source "$repo_root/scripts/lib/simulators.sh"
# shellcheck source=lib/testing.sh
source "$repo_root/scripts/lib/testing.sh"

if [ "$#" -eq 0 ]; then
  set -- "${snapshot_suites[@]}"
fi

# Sorted by suite, since each suite runs on its own device rather than SIMULATOR's.
phone_tests=()
wide_tests=()
for test_name in "$@"; do
  case "$(snapshot_device "$test_name")" in
    "$snapshot_phone_device")
      phone_tests+=("-only-testing:$test_name")
      ;;
    "$snapshot_wide_device")
      wide_tests+=("-only-testing:$test_name")
      ;;
    *)
      echo "error: $test_name isn't in CaroulineTests/SnapshotTests or CaroulineTests/WideSnapshotTests." >&2
      exit 1
      ;;
  esac
done

# Found before any pass, so a missing simulator stops the run here rather than after another's pass.
phone_udid=""
wide_udid=""
if [ "${#phone_tests[@]}" -gt 0 ]; then
  phone_udid=$(test_simulator "$snapshot_phone_device")
fi
if [ "${#wide_tests[@]}" -gt 0 ]; then
  wide_udid=$(test_simulator "$snapshot_wide_device")
fi

prepare_snapshot_artifacts

# Runs the `-only-testing` flags after simulator `$3`, of device `$2`, on it, as the run called `$1`.
# Text formats with the process locale, so tests launch in the one the baselines use. Parallel
# testing boots slow simulator clones, and failure diagnostics take a sysdiagnose that stalls every
# failing run for about ten minutes.
run_snapshot_tests() {
  local run=$1
  local device=$2
  local udid=$3
  shift 3
  clear_results "$run"
  local started
  started=$(date +%s)
  local status=0
  run_logged "$run" xcodebuild \
    -project Carouline.xcodeproj \
    -scheme Carouline \
    -destination "platform=iOS Simulator,id=$udid" \
    -derivedDataPath .build/xcode \
    -resultBundlePath "$(results_path "$run")" \
    -testLanguage en \
    -testRegion US \
    -parallel-testing-enabled NO \
    -collect-test-diagnostics never \
    "$@" \
    test || status=$?
  warn_about_springboard_crashes "$device" "$udid" "$started"
  return "$status"
}

# Checks the record run on device `$1`. A test that fails before it records, as when the simulator
# draws nothing, keeps its old baseline, which the verify pass can accept, since a small change stays
# within its precision.
require_every_snapshot_recorded() {
  local raw_log started recorded
  raw_log=$(log_path "record-$1")
  started=$(grep -cE "^[^ ]+ Test [^ ]+\(\) started\." "$raw_log" || true)
  recorded=$(grep -c "Automatically recorded snapshot" "$raw_log" || true)
  if [ "$started" -eq 0 ]; then
    echo "error: recording stopped, since no tests ran on $1. See any failures above, and check the test identifiers. Full log: $raw_log" >&2
    exit 1
  fi
  if [ "$recorded" -lt "$started" ]; then
    echo "error: recording stopped, since only $recorded of $started snapshots on $1 were recorded. See the failures above, then run the same command again. Full log: $raw_log" >&2
    exit 1
  fi
}

# Checks the flags after simulator `$2`, of device `$1`, against the baselines.
verify_on() {
  local run="verify-$1"
  local status=0
  run_snapshot_tests "$run" "$@" || status=$?
  if [ "$status" -ne 0 ]; then
    print_failure "$run"
    exit "$status"
  fi
  require_every_test_ran "$run" "${@:3}"
}

run_verify() {
  export TEST_RUNNER_SNAPSHOT_TESTING_RECORD=missing
  if [ "${#phone_tests[@]}" -gt 0 ]; then
    verify_on "$snapshot_phone_device" "$phone_udid" "${phone_tests[@]}"
  fi
  if [ "${#wide_tests[@]}" -gt 0 ]; then
    verify_on "$snapshot_wide_device" "$wide_udid" "${wide_tests[@]}"
  fi
}

if [ "$mode" = "verify" ]; then
  run_verify
  echo "Snapshot verification passed."
  exit 0
fi

# SnapshotTesting fails every test it records, by design, so a non-zero status here says
# nothing about whether the baselines are good. Swallow it, and judge by whether every test
# recorded and then by the verify pass below, which is what makes `record` safe to trust as a
# single command.
export TEST_RUNNER_SNAPSHOT_TESTING_RECORD=all
set +e
record_status=0
if [ "${#phone_tests[@]}" -gt 0 ]; then
  run_snapshot_tests "record-$snapshot_phone_device" "$snapshot_phone_device" "$phone_udid" "${phone_tests[@]}" || record_status=$?
  require_every_snapshot_recorded "$snapshot_phone_device"
fi
if [ "${#wide_tests[@]}" -gt 0 ]; then
  run_snapshot_tests "record-$snapshot_wide_device" "$snapshot_wide_device" "$wide_udid" "${wide_tests[@]}" || record_status=$?
  require_every_snapshot_recorded "$snapshot_wide_device"
fi
set -e

if [ "$record_status" -ne 0 ]; then
  echo "Snapshot record run exited $record_status; verifying recorded references..."
fi

run_verify
echo "Snapshots recorded and verified."
