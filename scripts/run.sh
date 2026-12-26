#!/bin/bash
set -euo pipefail

repo_root=$(git rev-parse --show-toplevel)
cd "$repo_root"

# shellcheck source=lib/simulators.sh
source "$repo_root/scripts/lib/simulators.sh"

usage="usage: $0 [-b|--build] [-s|--simulator] [-d|--device <name or UDID>] [-- <launch arguments>]"
build_first=0
# A reachable iPhone or iPad runs the app ahead of the simulator, unless `-s`, or a set `SIMULATOR`
# without `-d`, asks for the simulator.
simulator_only=0
# `-d` picks a device or simulator by name or UDID.
requested_device=""
# Everything after `--` goes to the app as launch arguments, such as `-DebugSampleProjects YES`.
launch_args=()
while [ $# -gt 0 ]; do
  case "$1" in
    -b|--build)
      build_first=1
      shift
      ;;
    -s|--simulator)
      simulator_only=1
      shift
      ;;
    -d|--device)
      if [ $# -lt 2 ]; then
        echo "error: $1 needs a device name or UDID" >&2
        echo "$usage" >&2
        exit 1
      fi
      requested_device=$2
      shift 2
      ;;
    --)
      shift
      launch_args=("$@")
      break
      ;;
    *)
      echo "error: unknown argument: $1" >&2
      echo "$usage" >&2
      exit 1
      ;;
  esac
done
if [ -n "${SIMULATOR:-}" ] && [ -z "$requested_device" ]; then
  simulator_only=1
fi

bundle_id="com.afollestad.Carouline"

# Prints `<udid>\t<name>` for each paired iPhone and iPad that devicectl can reach now, over USB or
# the network. Its State column reads "available (paired)" for one it can reach, and "connected"
# while a tunnel to it is open.
physical_devices() {
  local json
  json=$(mktemp -t carouline-devices)
  # Its JSON goes to a file, since the first run after an Xcode update prints that update's setup to
  # the output.
  xcrun devicectl list devices \
    --filter "Fidelity = 'physical' AND Platform = 'iOS' AND properties.connection.pairingState = 'paired' AND (State BEGINSWITH 'available' OR State = 'connected')" \
    --json-output "$json" --omit-deprecated-fields-in-json --quiet --timeout 10 >&2 ||
    echo "warning: couldn't look for real iPhones and iPads, for the reason above." >&2
  jq -r '.result.devices[]? | select(.properties.hardware.udid) | [.properties.hardware.udid, .properties.state.name] | @tsv' "$json"
  rm -f "$json"
}

udid=""
name=""
physical=0
if [ "$simulator_only" -eq 0 ]; then
  while IFS=$'\t' read -r device_udid device_name; do
    if [ -z "$requested_device" ] || [ "$requested_device" = "$device_udid" ] || [ "$requested_device" = "$device_name" ]; then
      udid=$device_udid
      name=$device_name
      physical=1
      break
    fi
  done < <(physical_devices)
fi
if [ -z "$udid" ]; then
  simulator_name=${requested_device:-${SIMULATOR:-"iPhone 18 Pro"}}
  IFS=$'\t' read -r udid name _ < <(find_simulator "$simulator_name") || true
  if [ -z "$udid" ]; then
    if [ -n "$requested_device" ]; then
      echo "error: no reachable device or available simulator named '$requested_device'. List them with 'xcrun devicectl list devices'." >&2
    else
      echo "error: no available simulator named '$simulator_name'. Set SIMULATOR to another device name." >&2
    fi
    exit 1
  fi
fi

if [ "$physical" -eq 1 ]; then
  app_path="$repo_root/.build/xcode/Build/Products/Debug-iphoneos/Carouline.app"
  build_args=(--device "$udid")
else
  app_path="$repo_root/.build/xcode/Build/Products/Debug-iphonesimulator/Carouline.app"
  build_args=()
fi

# macOS ships bash 3.2, where `set -u` treats an empty array as unbound, so expand it only when set.
if [ "$build_first" -eq 1 ]; then
  ./scripts/build.sh ${build_args[@]+"${build_args[@]}"}
elif [ ! -d "$app_path" ]; then
  echo "$(basename "$app_path") not found, building first..."
  ./scripts/build.sh ${build_args[@]+"${build_args[@]}"}
fi

if [ "$physical" -eq 1 ]; then
  xcrun devicectl device install app --device "$udid" --quiet "$app_path"
  # `--` keeps devicectl from reading launch arguments such as `-DebugSampleProjects` as its own options.
  xcrun devicectl device process launch --device "$udid" --terminate-existing --quiet -- "$bundle_id" ${launch_args[@]+"${launch_args[@]}"}
else
  xcrun simctl bootstatus "$udid" -b >/dev/null
  open -b com.apple.iphonesimulator --args -CurrentDeviceUDID "$udid" 2>/dev/null || true

  xcrun simctl terminate "$udid" "$bundle_id" >/dev/null 2>&1 || true
  xcrun simctl install "$udid" "$app_path"
  xcrun simctl launch "$udid" "$bundle_id" ${launch_args[@]+"${launch_args[@]}"}
fi

echo "Launched $bundle_id on $name ($udid)."
