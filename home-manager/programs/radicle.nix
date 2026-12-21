{
  # rad, git-remote-rad and the node's config. Run `rad auth` once to create the identity.
  # The node isn't a service: the key has a passphrase, so start it with `rad node start`.
  programs.radicle.enable = true;
}
