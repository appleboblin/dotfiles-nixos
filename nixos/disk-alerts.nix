# Desktop notifications for disk problems and low space. See "Disk alerts" in
# docs/layout.md.
{
  config,
  lib,
  pkgs,
  user,
  ...
}:
let
  cfg = config.custom.diskAlerts;

  disk-alerts = pkgs.writeShellApplication {
    name = "disk-alerts";
    runtimeInputs = [
      config.boot.zfs.package
      pkgs.coreutils
      pkgs.findutils
      pkgs.libnotify
      pkgs.smartmontools
      pkgs.util-linux
    ];
    text = ''
      user=${user}
      threshold=${toString cfg.spaceThreshold}
      ${builtins.readFile ./disk-alerts.sh}
    '';
  };
in
{
  options.custom.diskAlerts = {
    enable = lib.mkEnableOption "desktop notifications for disk problems and low space";

    spaceThreshold = lib.mkOption {
      type = lib.types.ints.between 1 94;
      default = 85;
      description = "How full a ZFS pool or /boot can get, in percent, before a notification.";
    };
  };

  config = lib.mkIf cfg.enable {
    # For `sudo disk-alerts test`, and smartctl because the notification says to run it
    environment.systemPackages = [
      disk-alerts
      pkgs.smartmontools
    ];

    systemd = {
      services.disk-alerts = {
        description = "Check disk health and free space";
        serviceConfig = {
          Type = "oneshot";
          StateDirectory = "disk-alerts";
          ExecStart = "${disk-alerts}/bin/disk-alerts check";
        };
      };

      timers.disk-alerts = {
        description = "Check disk health and free space every hour";
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnBootSec = "5min";
          OnCalendar = "hourly";
        };
      };
    };
  };
}
