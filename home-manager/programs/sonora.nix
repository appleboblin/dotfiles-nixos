{ inputs, ... }:
{
  imports = [ inputs.sonora.homeModules.default ];

  # No settings here on purpose: the app keeps its own in ~/.config/sonora
  programs.sonora.enable = true;
}
