# dotfiles

A personal, git-backed dotfiles repository to sync and manage my configs across machines while keeping secrets out of source control.

## Requirement

- [mise](https://mise.jdx.dev/)
- [brew](https://brew.sh/) (optional)

## Applying

First time (from the cloned repository):

```sh
./setup
```

Subsequent updates (from anywhere):

```sh
mise dot apply
```
