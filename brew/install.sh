#!/usr/bin/env bash
set -euo pipefail

if ! command -v brew >/dev/null 2>&1; then
  echo 'Homebrew not found; skipping Brewfile installation.' >&2
  exit 0
fi

brewfile="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/Brewfile"
if [[ "${HOMEBREW_NO_AUTO_UPDATE:-}" != "1" ]]; then
  brew update
fi
brew bundle install --upgrade --file="$brewfile"
