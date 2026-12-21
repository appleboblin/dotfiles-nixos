{ lib, ... }:
{
  # Off by default: no binary cache has radicle-node, so every build compiles it.
  # Turn it on for a host with `programs.radicle.enable = true;` in its home.nix.
  # It adds rad, git-remote-rad and the node's config. Run `rad auth` once to create the identity.
  # The node isn't a service: the key has a passphrase, so start it with `rad node start`.
  programs.radicle.enable = lib.mkDefault false;
}
