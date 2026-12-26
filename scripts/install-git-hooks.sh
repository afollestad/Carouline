#!/bin/sh
set -eu

# With this set, `cd` can look for a relative folder elsewhere, and prints where it went.
unset CDPATH

marker="# Installed by Carouline's scripts/install-git-hooks.sh."
# Checks for the flag, since a hook can run in other repos, and on branches with an older lint script.
# It goes first in a hook, since after its last command it would hide that one's failure.
lint_line='if grep -q -e --staged ./scripts/lint.sh 2>/dev/null; then ./scripts/lint.sh --staged --quiet || exit 1; fi'

common_dir=$(git rev-parse --git-common-dir)
hooks_dir=$(git rev-parse --git-path hooks)
pre_commit="$hooks_dir/pre-commit"

if [ -x "$pre_commit" ] && grep -Fq "$lint_line" "$pre_commit"; then
  echo "$pre_commit isn't Carouline's, but already lints each commit."
  exit 0
fi

if [ "$hooks_dir" = "$common_dir/hooks" ]; then
  mkdir -p "$hooks_dir"
fi

# `core.hooksPath` or a symlink can point at a folder every repo on this computer shares.
real_common_dir=$(cd "$common_dir" && pwd -P)
real_hooks_dir=$(cd "$hooks_dir" 2>/dev/null && pwd -P) || real_hooks_dir=$hooks_dir
case "$real_hooks_dir/" in
  "$real_common_dir"/*) ;;
  *)
    echo "error: git runs this repo's hooks from $real_hooks_dir, outside its git folder, so none was installed. To lint each commit, put this at the top of an executable pre-commit hook there, after its #! line:" >&2
    echo "  $lint_line" >&2
    exit 1
    ;;
esac

# Whether the hook in place is one this script wrote. The hashes are of the two it wrote before
# they had the marker.
is_ours() {
  [ ! -L "$pre_commit" ] || return 1
  grep -Fqx "$marker" "$pre_commit" && return 0
  case "$(git hash-object --no-filters "$pre_commit")" in
    9eefdd19f43f7255e59d0aa9376bf3a5c41ba671 | b02d1ff67b6bdc61a4617ee823d2f8b69609285c) return 0 ;;
  esac
  return 1
}

if { [ -e "$pre_commit" ] || [ -L "$pre_commit" ]; } && ! is_ours; then
  echo "error: $pre_commit isn't Carouline's, so it was left alone. To lint each commit, move it and run ./scripts/install-git-hooks.sh again, or make it executable with this at its top, after its #! line:" >&2
  echo "  $lint_line" >&2
  exit 1
fi

cat > "$pre_commit" <<'HOOK'
#!/bin/sh
# Installed by Carouline's scripts/install-git-hooks.sh.
set -eu

repo_root=$(git rev-parse --show-toplevel)
cd "$repo_root"

# Every branch shares this hook. Some have an older lint script without `--staged`, and some, like
# `gh-pages`, have none and nothing for it to lint.
if grep -q -e --staged ./scripts/lint.sh 2>/dev/null; then
  ./scripts/lint.sh --staged --quiet
elif [ -f ./scripts/lint.sh ]; then
  ./scripts/lint.sh --quiet
fi
git diff --cached --check
HOOK

chmod +x "$pre_commit"

echo "Installed git pre-commit hook."
