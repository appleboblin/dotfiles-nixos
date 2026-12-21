# Shared by every Framework 13 board. Board-specific bits: amd.nix / intel.nix (picked in flake.nix).
{
  lib,
  pkgs,
  user,
  ...
}:
{
  imports = [
    ./bluetooth-power.nix
    ./kanata.nix
    ./low-battery-shutdown.nix
    ./pcloud-triggers.nix
  ];

  boot.zfs.requestEncryptionCredentials = true;

  networking.hostId = "3f4e9fd8";

  # SSH from the home LAN as well as Tailscale. The rule matches the source
  # address, so it also applies on any other network that uses 192.168.88.0/24.
  networking.firewall.extraCommands = ''
    iptables -A nixos-fw -p tcp -s 192.168.88.0/24 --dport 22 -j nixos-fw-accept
  '';
  networking.firewall.extraStopCommands = ''
    iptables -D nixos-fw -p tcp -s 192.168.88.0/24 --dport 22 -j nixos-fw-accept || true
  '';

  hardware = {
    bluetooth = {
      enable = true;
      powerOnBoot = false;
    };
    # rawDeviceName is set per board by the nixos-hardware module
    framework.laptop13.audioEnhancement.enable = true;
  };

  # virtualisation.libvirtd.enable = true;
  # virtualisation.docker.enable = true;

  environment.systemPackages = with pkgs; [
    fw-ectool
    framework-tool
    powertop
  ];

  custom.games.enable = false;

  # sudo powertop --auto-tune
  powerManagement.powertop.enable = true;

  services = {
    fwupd.enable = true;

    # Snapshots of /home so deleted or broken files can be restored:
    # hourly ones kept for a day and daily ones kept for two weeks
    sanoid = {
      enable = true;
      datasets."NIXROOT/home" = {
        autosnap = true;
        autoprune = true;
        hourly = 24;
        daily = 14;
        monthly = 0;
        yearly = 0;
      };
    };

    libinput.enable = true;
    libinput.touchpad.disableWhileTyping = lib.mkForce true;
    hardware.bolt.enable = true;

    fprintd.enable = true;

    logind.settings.Login = {
      HandlePowerKey = "lock";
      # Lid close: logind suspends (works at the greeter too); Noctalia locks
      # first via lockscreen.lock_before_suspend (default true).
    };

    speechd.enable = true;
  };

  systemd = {
    services = {
      # the fingerprint reader stops responding after suspend until fprintd restarts
      restart-fprintd-after-resume = {
        description = "Restart fprintd after resume";
        wantedBy = [
          "suspend.target"
          "hibernate.target"
          "hybrid-sleep.target"
          "suspend-then-hibernate.target"
        ];
        after = [
          "suspend.target"
          "hibernate.target"
          "hybrid-sleep.target"
          "suspend-then-hibernate.target"
        ];
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${pkgs.systemd}/bin/systemd-run --on-active=2 ${pkgs.systemd}/bin/systemctl restart fprintd.service";
        };
      };

      pcloud-presleep = {
        description = "Stop pCloud before sleep";
        wantedBy = [ "sleep.target" ];
        before = [ "sleep.target" ];
        serviceConfig = {
          Type = "oneshot";
          User = user;
        };
        # Not "systemctl -M user@", see pcloud-kick in pcloud-triggers.nix
        script = ''
          XDG_RUNTIME_DIR="/run/user/$(id -u)"
          export XDG_RUNTIME_DIR
          [[ -S $XDG_RUNTIME_DIR/systemd/private ]] || exit 0
          systemctl --user stop pcloud.service
        '';
      };
    };

  };

  security = {
    pam = {
      services = {
        login.fprintAuth = false;
        greetd.fprintAuth = false;
        sudo.fprintAuth = false;
        # The other ways to become root: pkexec and GUI prompts, su, and run0
        polkit-1.fprintAuth = false;
        su.fprintAuth = false;
        systemd-run0.fprintAuth = false;
      };
    };
  };
}
