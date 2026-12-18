{
  lib,
  ...
}:
{
  programs.foot = {
    enable = true;
    server.enable = true;
    settings = {
      main = {
        font = lib.mkDefault "MesloLGS Nerd Font Mono:size=16";
        shell = "fish";
        pad = "8x8";
      };
      cursor = {
        style = "block";
        blink = "yes";
      };

      colors-dark.alpha = "0.95";
      colors-light.alpha = "0.95";
    };
  };
}
