# Working on this repo

This is a NixOS and Home Manager flake with three hosts: `desktop`, `framework`, and `framework-intel`. No machine runs `framework-intel` yet. Read `README.md` and `docs/layout.md` first.

## Git workflow

`main` is protected. Changes only land through a pull request, and `build (desktop)`, `build (framework)`, and `fmt` have to pass. Pull requests are squash merged.

1. Make a branch from the latest `main` with `git switch -c <short-topic> origin/main`. Never commit to `main`.
2. Put unrelated changes on separate branches, since each becomes its own pull request.
3. Before stopping for review, run `nix fmt` and build every host the change affects. Documentation-only changes (`.md` files, `docs/`, `.claude/`, `.gitignore`) don't need a build, and CI skips the builds for them.
4. Leave the changes uncommitted in the working tree, then stop and report the branch name and what changed. The owner reviews every change locally with `git diff` before it goes to GitHub. `git add` new files so the flake can see them, but don't commit.
5. Commit only when the owner asks, with a clear commit message.
6. Push with `git push -u origin <branch>` and open a pull request with `gh pr create` only when the owner asks for that change. Write the title and description in the format below. Then stop again: the owner reviews the pull request and either merges it or tells you to merge it.
7. Only merge when the owner has said so for that specific pull request, and only once the required checks pass. Use `gh pr merge <N> --squash`. Each merge asks the owner for permission. You may rewrite the squash message with `--subject "<summary>"` and `--body "<bullets>"` when that summarizes the pull request better, for example after many commits. Keep the same format, and end the body with the `Co-Authored-By` line, because GitHub doesn't add it to a message you pass yourself. Never use `--auto` or `--admin`, and never change rulesets or repo settings.

## Pull request title and description

The repo squash-merges with the pull request title and description as the default commit message, and GitHub adds "(#N)" to the title. That default is there so the owner can merge on GitHub without editing anything, so write the description as a commit message.

- Title: a short summary in plain words, like "Drop the LocalSend zlib wrapper". No `type:` prefix.
- Description: summary bullets first, then a `## Testing` section. Add a `## Notes` section only when something needs explaining. If the pull request changes, update the description to match.
- No diff blocks in PR descriptions or PR comments. GitHub already shows the changes.
- Don't put a `Co-Authored-By` line or a "Generated with Claude Code" line in the description. Commits keep their `Co-Authored-By` line, and GitHub copies it into the squash commit by itself, so writing it here would add it twice.

```
- <what changed>
- <why, if it isn't obvious>

## Testing
- <what was built or run, and what the owner tested on hardware>
```

## Checking a change

- A flake only sees files that git tracks, so `git add` new files before building.
- `nix flake check` checks that every host evaluates.
- Build a host with `nix build --no-link .#nixosConfigurations.<host>.config.system.build.toplevel`.
- Changes in `nixos/` or `home-manager/` affect all three hosts. Changes in `hosts/framework/` affect both Framework hosts. Changes in `hosts/desktop/` only affect the desktop.
- If a change breaks `framework-intel`, say so in the pull request. It isn't in use, so it shouldn't hold the pull request back.
- Don't switch to a new generation with `nixos-rebuild switch`, `nh os switch`, or `rebuild` unless the owner asks. Tell the owner what to test on the real machine.

## Conventions

- Put settings where `docs/layout.md` says they go.
- In shared modules, use `lib.mkDefault` for values a host might want to change.
- Write scripts with `pkgs.writeShellApplication` and list their tools in `runtimeInputs`. It runs shellcheck when it builds.
- When behaviour, keybinds, or the workflow change, update the matching page in `docs/`.
