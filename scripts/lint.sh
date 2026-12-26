#!/bin/sh
set -eu

# Homebrew tools such as xcsift and swiftlint can be missing from PATH in git hooks and GUI-launched shells.
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

repo_root=$(git rev-parse --show-toplevel)
cd "$repo_root"

if ! command -v swiftlint >/dev/null 2>&1; then
  echo "error: swiftlint is required. Install it with Homebrew or run ./scripts/setup.sh." >&2
  exit 1
fi

# `--staged` lints what's about to be committed, from a copy of the index, since a file on disk can
# differ from its staged version. Relative paths then read as the repo's own.
if [ "${1:-}" = "--staged" ]; then
  shift
  staged=$(mktemp -d "${TMPDIR:-/tmp}/carouline-lint.XXXXXX")
  trap 'rm -rf "$staged"' EXIT
  git ls-files -z -- .swiftlint.yml '*.swift' | git checkout-index -z --stdin --prefix="$staged/"
  cd "$staged"
  set -- --no-cache --reporter relative-path "$@"
fi

swiftlint "$@"
