{ config, pkgs, ... }:
let
  # umbriel ignores wl-mirror's fullscreen-on-output request and has no
  # move-to-named-output action, so place the mirror with one rule per
  # connector it could be on (AMD board exposes DP-1..DP-8, docks add more)
  connectors =
    builtins.genList (i: "DP-${toString (i + 1)}") 16
    ++ builtins.genList (i: "HDMI-A-${toString (i + 1)}") 4;

  # present cycle|off|extend|mirror|status, plus `present watch`.
  # off -> extend (preview of the external output on eDP-1)
  #     -> mirror (eDP-1 fullscreen on the external output) -> off
  # wl-mirror runs as the transient unit present-mirror; present-watch
  # runs only while a mode is active and calls `present off` on unplug.
  # The logic is in pkgs/umbriel-tools/src/present.rs.
  umbriel-tools = pkgs.callPackage ../../pkgs/umbriel-tools {
    noctalia = config.programs.noctalia.package;
  };
in
{
  # keybinds.nix already installs umbriel-tools, which provides `present`.

  # started by `present` only while presenting, so nothing runs otherwise
  systemd.user.services.present-watch = {
    Unit = {
      Description = "Leave presentation mode when the external output disconnects";
      PartOf = [ "graphical-session.target" ];
    };
    Service.ExecStart = "${umbriel-tools}/bin/umbriel-tools present watch";
  };

  programs.umbriel.settings = {
    keybinds."Mod+P" = {
      action = "spawn present cycle";
      repeat = false;
    };

    window_rule = [
      {
        match.title = "^present-preview$";
        default_output = "eDP-1";
        default_floating = true;
        default_pinned = true;
        default_floating_size_px = {
          width = 480;
          height = 270;
        };
        default_position = {
          x = 16;
          y = 16;
          anchor = "bottom_right";
        };
      }
    ]
    ++ map (o: {
      match.title = "^present-mirror ${o}$";
      default_output = o;
      default_fullscreen = true;
    }) connectors;
  };
}
