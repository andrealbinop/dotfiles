#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
image="${SANDBOX_IMAGE:-ghcr.io/homebrew/brew:latest}"

if ! command -v docker >/dev/null 2>&1; then
  echo "Error: 'docker' not found in PATH." >&2
  exit 1
fi

if ! docker info >/dev/null 2>&1; then
  echo "Error: Docker engine is not running. Start your Docker engine before running this test." >&2
  exit 1
fi

docker_args=(
  run
  --rm
  -v "$repo_root:/mnt/dotfiles:ro"
  -v "dotfiles-test-brew-cache:/home/linuxbrew/.brew-cache"
  -v "dotfiles-test-mise-cache:/home/linuxbrew/.mise-cache"
  -e "XDG_CACHE_HOME=/home/linuxbrew/.cache"
  -e "HOMEBREW_CACHE=/home/linuxbrew/.brew-cache"
  -e "MISE_CACHE_DIR=/home/linuxbrew/.mise-cache"
  -e "MISE_YES=1"
  -e "HOMEBREW_NO_AUTO_UPDATE=1"
  -e "HOMEBREW_NO_INSTALL_CLEANUP=1"
  -e "HOMEBREW_NO_ENV_HINTS=1"
  -e "MISE_DISABLE_TOOLS=${MISE_DISABLE_TOOLS:-}"
)

if [[ -n "${GITHUB_TOKEN:-}" ]]; then
  docker_args+=(-e "GITHUB_TOKEN")
fi

# shellcheck disable=SC2016
container_script='
set -euo pipefail

echo "==> Copying dotfiles into clean \$HOME/dotfiles"
mkdir -p "$HOME/dotfiles"
(
  cd /mnt/dotfiles
  shopt -s dotglob nullglob
  tar \
    --exclude=".git" \
    --exclude="config/mise/config.local.toml" \
    --exclude=".tmp" \
    --exclude="logs" \
    -cf - * | tar -C "$HOME/dotfiles" -xf -
)

echo "==> Running \$HOME/dotfiles/setup"
"$HOME/dotfiles/setup"

eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"

echo "==> Verifying mise dot status and idempotent re-apply"
MISE_GLOBAL_CONFIG_FILE="$HOME/dotfiles/config/mise/config.toml" mise dot status
MISE_GLOBAL_CONFIG_FILE="$HOME/dotfiles/config/mise/config.toml" mise dot apply

echo "==> Sandbox test passed"
'

if ! docker run --rm \
  -v "dotfiles-test-brew-cache:/home/linuxbrew/.brew-cache" \
  -v "dotfiles-test-mise-cache:/home/linuxbrew/.mise-cache" \
  "$image" test -w /home/linuxbrew/.brew-cache -a -w /home/linuxbrew/.mise-cache; then
  docker run --rm --user root \
    -v "dotfiles-test-brew-cache:/home/linuxbrew/.brew-cache" \
    -v "dotfiles-test-mise-cache:/home/linuxbrew/.mise-cache" \
    "$image" chown -R linuxbrew:linuxbrew /home/linuxbrew/.brew-cache /home/linuxbrew/.mise-cache
fi

exec docker "${docker_args[@]}" "$image" bash -euo pipefail -c "$container_script"
