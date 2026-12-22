# CI and updates

[← README](../README.md)

There are two GitHub Actions workflows in `.github/workflows/`.

## check.yml

| Job     | When it runs                                | What it does                                              |
| ------- | ------------------------------------------- | --------------------------------------------------------- |
| `fmt`     | On pull requests, pushes to `main`, and by hand | Fails if any `.nix` file isn't formatted          |
| `changes` | On pull requests and by hand                | Checks whether the pull request only changes documentation |
| `build`   | On pull requests and by hand                | Builds `desktop`, `framework`, and `framework-intel` at the same time |

The build job clears space on the runner first. It also pulls Noctalia, Umbriel, and Catppuccin from their binary caches, so CI doesn't have to compile them.

Pull requests that only change documentation skip the builds. That means every changed file is a `.md` file, something in `docs/` or `.claude/`, or `.gitignore`. The build jobs still run, but they pass within seconds, so only `fmt` really has to finish. Any other change, including changes to the workflows, builds every host as usual. The jobs can't just be skipped, because GitHub would keep waiting for the required build checks.

## update.yml

Every Monday at 07:37 UTC, this workflow updates `flake.lock` and opens a pull request. It doesn't merge by itself. The checks only prove that the new versions build, not that they're safe, and code from the flake inputs runs as root.

Before merging, look at what changed in the smaller inputs, such as Noctalia, Umbriel, and VPN-Confinement. Waiting a few days also gives people time to notice a bad release. After merging, run `update` on each machine.

The same pull request also moves `nixpkgs-master`, a second copy of nixpkgs that follows the `master` branch. Claude Code comes from it, because new versions reach `master` days before `nixos-unstable`. Nothing else should use it. To get a Claude Code release before the Monday update, run `nix flake update nixpkgs-master` and then `rebuild`.

Every action in the workflows is pinned to a commit hash, because a tag can be moved to different code later. The comment after the hash says which version it is.

Dependabot keeps those pins up to date, using `.github/dependabot.yml`. Once a month it opens one pull request that moves every outdated action to its newest release, with the new hash and version comment. It doesn't merge by itself either. Check the release notes of each action before merging, since the workflows run that code.

The workflow uses a personal token stored as `GH_TOKEN_FOR_UPDATES`. Pull requests opened with GitHub's default token don't start other workflows, so the builds would never run without it.

## Rules on main

`main` is protected by a repository ruleset.

- Changes have to go through a pull request. Nobody can push to `main` directly. Approvals aren't required, because GitHub doesn't let you approve your own pull request.
- `build (desktop)`, `build (framework)`, and `fmt` must pass before a pull request can merge.
- Pull requests are squash merged, so each one becomes a single commit on `main`. The commit uses the pull request's title and description, so write the description as a summary. Merge commits and rebase merges are turned off.
- `main` can't be deleted or force-pushed. Branches are deleted automatically after they merge.
- As an admin, you can still merge a pull request whose checks failed, for example when a binary cache is down. You still can't push to `main` directly.

`build (framework-intel)` still runs, but it isn't required, because no machine uses that host yet ([more on that](framework.md)). If it fails, the pull request can still merge. Add it to the required checks once the Intel board is in use.

## Working with Claude Code

Claude Code uses your `git` and `gh` login, so GitHub can't tell its actions apart from yours. Two files in the repo keep it working through pull requests.

- `CLAUDE.md` tells it to work on a branch, build, open a pull request, and then stop. You either merge the pull request yourself or tell Claude Code to merge it.
- `.claude/settings.json` makes every merge command ask you for permission first, so Claude Code can't merge without your OK. It also blocks auto-merge, merging past failed checks with `--admin`, pushing to `main`, force-pushing, and changing rulesets or repo settings. These rules also apply in auto mode.

To change the rules, edit the ruleset on GitHub under Settings → Rules → Rulesets → `main`, and edit `.claude/settings.json`. Personal overrides go in `.claude/settings.local.json`, which git ignores.

## Running the checks locally

```sh
nix fmt                  # format everything
nix flake check          # make sure every host evaluates
nix build .#nixosConfigurations.desktop.config.system.build.toplevel   # build one host
```

`rebuild` only builds the machine you're on. If you change something shared, build the other hosts too, or open a pull request and let CI build them.
