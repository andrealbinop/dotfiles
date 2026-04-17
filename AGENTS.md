# AI assistant context for dotfiles

---
**AI assistants: You must honor the guidelines in [CONTRIBUTING.md](./CONTRIBUTING.md) for all code, doc, and config changes, including commit and PR conventions.**
---

## Repository workflow
- Keep one directory per app/config (for example: `git/`, `ssh/`, `ghostty/`, `mise/`, `opencode/`).
- If app coverage changes, update this file and `setup` per [CONTRIBUTING.md](./CONTRIBUTING.md).
- Keep changes minimal and scoped to the app being edited.

## Setup script ([setup](./setup))
- On macOS, installs Homebrew (if needed) and runs packages from [Brewfile](./Brewfile).
- Symlinks configs for:
  - git: `~/.config/git/config`
  - ssh: `~/.ssh/config`
  - mise: `~/.config/mise/config.toml`
  - ghostty: `~/.config/ghostty/config`
  - opencode: `~/.config/opencode/opencode.json`
- Adds `sindresorhus/pure` prompt setup and `mise activate zsh` to `.zshrc` if missing.
- Installs `fnox` through `mise` when enabling mise in `.zshrc`.

## AI assistance scenarios

### 1) Add or modify app config (documentation-first)
When adding a new app config or editing an existing one:
- Always use official app documentation as source of truth. Never invent or guess settings.
- Confirm setting names, accepted values, and deprecations from docs before editing files.
- Mirror this repository layout:
  - Create or update app files under `<app>/`.
  - Update [setup](./setup) symlink logic for new app coverage.
  - Update [Brewfile](./Brewfile) if package installation is required.
  - Update [AGENTS.md](./AGENTS.md) and [README.md](./README.md) when behavior/coverage changes.
- If docs are ambiguous or missing, stop and ask the user instead of improvising.

### 2) Security review before publishing
This is a public dotfiles repository. Before finishing any change:
- Review changed files for secrets and sensitive data.
- Ensure `.gitignore` security patterns remain intact (especially key/env patterns).
- Check that no private keys, tokens, passwords, or machine-specific secrets were added.
- If adding a new app/config that may contain secrets, validate whether file patterns should be ignored.
- If a potential secret is found, do not continue normal edits until risk is called out and addressed.

Suggested checks:
- Search for obvious secret patterns in changed files.
- Verify no key material blocks were introduced (for example, `BEGIN ... PRIVATE KEY`).
- Confirm only share-safe config values are committed.

### 3) Documentation support and settings troubleshooting
When asked to verify or troubleshoot settings:
- Identify the target app and config file first.
- Compare current settings directly against official docs.
- Call out invalid, deprecated, or version-specific settings explicitly.
- Suggest minimal corrective edits and explain why each fix matches docs.
- Provide practical validation steps when possible (for example: app CLI checks or config inspection commands).
- If troubleshooting reveals repo/documentation drift, update [README.md](./README.md) and [AGENTS.md](./AGENTS.md).

## Helper scripts ([scripts](./scripts/))
- [scripts/macos-set-defaults.sh](./scripts/macos-set-defaults.sh): applies macOS UI and performance defaults.
- [scripts/tart-init.sh](./scripts/tart-init.sh): creates and runs a Tart VM for dotfiles testing.


