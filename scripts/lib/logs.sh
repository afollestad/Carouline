# shellcheck shell=bash
# Shared by build.sh, test.sh and snapshots.sh, which source it after `cd`-ing to the repo root.

# Prints the path of the raw log of the run called `$1`.
log_path() {
  echo "$PWD/.build/logs/$1.log"
}

# Runs the command after `$1`, the run's name, and returns its status. Its raw output goes to the
# run's log, and xcsift's summary of it to the console, or all of it without xcsift or with
# `use_xcsift` off.
run_logged() {
  local log
  log=$(log_path "$1")
  shift
  mkdir -p "${log%/*}"
  local status=0
  if [ "${use_xcsift:-true}" = true ] && command -v xcsift >/dev/null 2>&1; then
    "$@" 2>&1 | tee "$log" | xcsift -f toon -w || status=${PIPESTATUS[0]}
  else
    "$@" 2>&1 | tee "$log" || status=${PIPESTATUS[0]}
  fi
  return "$status"
}

# Says why the run called `$1` failed, from its log, since xcsift leaves some errors out: the first
# errors and failed tests' issues with the lines that explain them, or the log's end when it has none.
# Skips Swift's second copy of an error. An `error:` with no space after it isn't a cause, since
# xcodebuild lists each device it can't use that way. Reads bytes, since a broken character stops awk.
print_failure() {
  local log
  log=$(log_path "$1")
  local causes
  causes=$(LC_ALL=C awk '
    /^[ \t]*$/ || /[|`]- error:/ || /linker command failed/ || /^ld: warning:/ { next }
    {
      if (/error: / || /^(ld:|Undefined symbols|duplicate symbol) / || /^✘ .* recorded an issue/) {
        keep = !seen[$0]++
        explained = /:$/
      } else if (!/^↳/ && !(explained && /^[ \t]/)) keep = 0
    }
    keep { print; if (++count == 10) exit }' "$log")
  echo ""
  if [ -n "$causes" ]; then
    echo "$causes"
  else
    tail -n 20 "$log"
  fi
  echo "Full log: $log"
} >&2
