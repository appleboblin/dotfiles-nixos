# Run pcloud-watch (home-manager, ./pcloud.nix) as soon as Wi-Fi or AC power
# changes, instead of waiting up to 2 minutes for its timer. The timer stays
# for the grace periods and the low battery check.
{ pkgs, user, ... }:
let
  systemctl = "${pkgs.systemd}/bin/systemctl";

  nm-hook = pkgs.writeShellApplication {
    name = "pcloud-nm-hook";
    runtimeInputs = [ pkgs.systemd ];
    text = ''
      # NetworkManager passes the interface and the action
      case "''${2:-}" in
        up | down | connectivity-change)
          systemctl start --no-block pcloud-kick.service
          ;;
      esac
    '';
  };
in
{
  # Both triggers go through one system service, which reaches the user's
  # session the same way pcloud-presleep in configuration.nix does.
  systemd.services.pcloud-kick = {
    description = "Run pcloud-watch now after a Wi-Fi or power change";
    serviceConfig = {
      Type = "oneshot";
      User = user;
    };
    # Not "systemctl -M user@": that opens a login session without a password.
    # When Wi-Fi connects before login, it starts gnome-keyring locked, and the
    # real login then can't unlock it.
    script = ''
      XDG_RUNTIME_DIR="/run/user/$(id -u)"
      export XDG_RUNTIME_DIR
      # Nothing to do when the user isn't logged in
      [[ -S $XDG_RUNTIME_DIR/systemd/private ]] || exit 0
      systemctl --user start --no-block pcloud-watch.service || true
    '';
  };

  networking.networkmanager.dispatcherScripts = [
    {
      type = "basic";
      source = "${nm-hook}/bin/pcloud-nm-hook";
    }
  ];

  # Plugging in or unplugging the charger
  services.udev.extraRules = ''
    SUBSYSTEM=="power_supply", ACTION=="change", ATTR{type}=="Mains", RUN+="${systemctl} start --no-block pcloud-kick.service"
  '';
}
