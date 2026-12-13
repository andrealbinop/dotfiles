# dotfiles

A personal, git-backed dotfiles repository to sync and manage my configs across machines while keeping secrets out of source control.

## Requirement

[mise](https://mise.jdx.dev/)

## Applying

First time (from the cloned repository):

```sh
MISE_GLOBAL_CONFIG_FILE="$PWD/config/mise/config.toml" mise dot apply
```

Subsequent updates (from anywhere):

```sh
mise dot apply
```
