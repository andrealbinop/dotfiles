#!/usr/bin/env bash
set -euo pipefail

# Homebrew is only used for macOS apps and stable bootstrap paths.
[[ "$(uname -s)" == Darwin ]] || exit 0

if ! command -v brew >/dev/null 2>&1; then
  echo 'Homebrew not found; skipping Brewfile installation.' >&2
  exit 0
fi

brewfile="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/Brewfile"
brew update
brew bundle install --upgrade --file="$brewfile"
