#!/bin/sh
set -eu

hooks_dir=$(git rev-parse --git-path hooks)
pre_commit="$hooks_dir/pre-commit"

mkdir -p "$hooks_dir"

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
