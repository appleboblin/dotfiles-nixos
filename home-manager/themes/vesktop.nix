# Catppuccin's Discord theme as a local Vesktop theme, so it doesn't have to
# be downloaded every time Vesktop starts. It's turned on once in Vesktop's
# settings (README.md, "After installing"). Home Manager doesn't manage
# Vencord's settings file, so plugin settings can still be changed in the app.
#
# catppuccin/discord has no releases, so this pins a commit of its gh-pages
# branch. To update it, point rev at a newer commit and update the hash.
{ pkgs, ctp, ... }:
let
  rev = "0d8c7aaea33c655bb9e4c93d352a28f3baa69a75";
  name = "catppuccin-${ctp.flavor}-${ctp.accent}.theme.css";
in
{
  xdg.configFile."vesktop/themes/${name}".source = pkgs.fetchurl {
    url = "https://raw.githubusercontent.com/catppuccin/discord/${rev}/dist/${name}";
    hash = "sha256-sJV6D5kWul6jmr/NuWlhV/9ouie/ykpdyFUs3e1ruXE=";
  };
}
