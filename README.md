# dotfiles

A personal, git-backed dotfiles repository to sync and manage my configs across machines while keeping secrets out of source control.

## Requirement

- [mise](https://mise.jdx.dev/)
- [brew](https://brew.sh/) (optional)
- [docker](https://www.docker.com/) (required for running tests; a running Docker engine must be configured and started beforehand)

## Applying

First time (from the cloned repository):

```sh
./setup
```

Subsequent updates (from anywhere):

```sh
mise dot apply
```

## Testing

Install the test tools and run the linters:

```sh
mise -C test install
mise -C test run lint
```

Run `./setup` and `mise dot apply` in an isolated Linux + Homebrew container (requires a running Docker engine):

```sh
mise -C test run test
```

