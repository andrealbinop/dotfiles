#!/usr/bin/env bash
set -euo pipefail

if ! fish_bin="$(command -v fish)"; then
  exit 0
fi

if [[ "$(uname -s)" == "Darwin" ]]; then
  current_shell="$(dscl . -read "/Users/$(id -un)" UserShell 2>/dev/null | awk '{print $2}')"
else
  current_shell="$(getent passwd "$(id -un)" 2>/dev/null | cut -d: -f7 || printf '%s' "${SHELL:-}")"
fi

if [[ "$current_shell" != "$fish_bin" ]]; then
  if ! grep -qxF "$fish_bin" /etc/shells; then
    printf '%s\n' "$fish_bin" | sudo tee -a /etc/shells >/dev/null
  fi
  if [[ "$(uname -s)" != "Darwin" ]] && sudo -n true 2>/dev/null; then
    sudo chsh -s "$fish_bin" "$(id -un)"
  elif [[ -t 0 ]]; then
    chsh -s "$fish_bin"
  fi
fi

if ! "$fish_bin" -c 'functions -q fisher'; then
  "$fish_bin" -c 'curl -sL https://raw.githubusercontent.com/jorgebucaran/fisher/main/functions/fisher.fish | source && fisher install jorgebucaran/fisher'
fi

"$fish_bin" -c 'set -U fish_greeting ""'
"$fish_bin" -c 'fisher update'
