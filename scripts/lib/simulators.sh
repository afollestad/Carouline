# shellcheck shell=bash
# Shared by run.sh, test.sh, snapshots.sh and screenshots.sh.

# Prints `<udid>\t<name>\t<device type>` for the simulator with this name or UDID on the newest iOS
# that has one, or on iOS `$2` when it's given, or nothing. A runtime's version comes from the
# runtime itself, since its identifier can end in a device's name, as iPhone Duo's does.
find_simulator() {
  xcrun simctl list --json |
    jq -r --arg device "$1" --arg version "${2:-}" '
      (.runtimes | map({key: .identifier, value: .version}) | from_entries) as $versions
      | [.devices | to_entries[] | ($versions[.key] // empty) as $runtime | .value[]
          | select(.isAvailable and (.name == $device or .udid == $device))
          | select($version == "" or $runtime == $version or ($runtime | startswith($version + ".")))
          | . + {order: ($runtime | split(".") | map(tonumber))}]
      | sort_by(.order) | last // empty | [.udid, .name, .deviceTypeIdentifier] | @tsv'
}
