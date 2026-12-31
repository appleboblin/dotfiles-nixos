{
  config,
  lib,
  pkgs,
  user,
  ...
}:
{
  boot.zfs.requestEncryptionCredentials = false;

  networking.hostId = "b709075d";

  hardware = {
    graphics = {
      # opencl
      extraPackages = with pkgs; [
        rocmPackages.clr.icd
      ];
    };

    # bluetooth
    bluetooth = {
      enable = true;
      powerOnBoot = lib.mkForce true;
      settings = {
        General = {
          Experimental = true;
          FastConnectable = true;
        };
        Policy.AutoEnable = true;
      };
    };

    # Xone kernel driver for xbox controller
    xone.enable = true;
  };

  # virtualisation.libvirtd.enable = true;
  # virtualisation.docker.enable = true;

  # AMDGPU Controller
  # https://wiki.nixos.org/wiki/AMD_GPU
  # https://github.com/paschoal/dotfiles/blob/master/hardware/radeon/default.nix
  environment = {
    sessionVariables = {
      HIP_VISIBLE_DEVICES = "0";
      ROCR_VISIBLE_DEVICES = "0";
    };
    systemPackages = with pkgs; [
      amdgpu_top
    ];
  };

  # recommended for ROCm systems
  # https://rocm.docs.amd.com/projects/install-on-linux/en/docs-6.0.0/how-to/prerequisites.html
  users.users.${user} = {
    description = "${user}";
    extraGroups = [
      "video"
      "render"
    ];
  };

  services = {
    lact.enable = true;
    speechd.enable = true;
    transmission.enable = false;
    hardware.bolt.enable = true;
    # Wake from suspend: BT wake broke for some reason
    udev.extraRules = ''
      ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="2357", ATTR{idProduct}=="0604", ATTR{power/wakeup}="disabled"
      ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="2109", ATTR{idProduct}=="2817", ATTR{power/wakeup}="enabled"
      ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="1d50", ATTR{idProduct}=="615e", ATTR{power/wakeup}="enabled"
    '';
    openssh.openFirewall = true;
  };

  # Ollama
  services.ollama = {
    enable = true;
    package = pkgs.ollama-rocm; # replaces the removed `acceleration = "rocm"`
    host = "127.0.0.1"; # the Pi comes in through ollama-on-demand
    port = 11434;
    environmentVariables = {
      OLLAMA_KEEP_ALIVE = "30m"; # keep the model loaded between photos
      OLLAMA_CONTEXT_LENGTH = "16384"; # cap context to leave VRAM headroom
    };
  };

  # Not started at boot. The first request to 192.168.88.3:11434 starts it, and it
  # stops after 30 minutes without one. Requests to 127.0.0.1 don't start it or keep
  # it running, because every open OpenCode asks there for the model list all day.
  systemd.sockets.ollama-on-demand = {
    wantedBy = [ "sockets.target" ];
    listenStreams = [ "192.168.88.3:11434" ];
    socketConfig = {
      FreeBind = true; # the network may not be up yet
      # Drop the connection about 2 minutes after the Pi vanishes without closing it.
      # The 30 minutes only count while no connection is open.
      KeepAlive = true;
      KeepAliveTimeSec = 60;
      KeepAliveIntervalSec = 10;
      KeepAliveProbes = 6;
    };
  };
  systemd.services.ollama-on-demand = {
    description = "Start Ollama when the Pi asks for it";
    requires = [
      "ollama.service"
      "ollama-on-demand.socket"
    ];
    after = [
      "ollama.service"
      "ollama-on-demand.socket"
    ];
    serviceConfig.ExecStart = "${config.systemd.package}/lib/systemd/systemd-socket-proxyd --exit-idle-time=30min 127.0.0.1:11434";
  };
  systemd.services.ollama = {
    wantedBy = lib.mkForce [ ];
    unitConfig.StopWhenUnneeded = true;
    # Counts as started once it answers, so the first request isn't refused
    postStart = "${lib.getExe pkgs.curl} -s --retry 60 --retry-delay 1 --retry-connrefused -o /dev/null http://127.0.0.1:11434/api/version";
  };

  # Allow only the Pi to reach port 11434. Use ONE of these.
  # Tailscale accepts everything from its own interface before nixos-fw runs, so
  # tailnet traffic to the port is dropped earlier, in mangle. The -D comes first
  # because a firewall reload runs extraCommands again without extraStopCommands.
  # iptables firewall (NixOS default):
  networking.firewall.extraCommands = ''
    iptables -A nixos-fw -p tcp -s 192.168.88.2 --dport 11434 -j nixos-fw-accept
    ip46tables -t mangle -D PREROUTING -i ${config.services.tailscale.interfaceName} -p tcp --dport 11434 -j DROP 2>/dev/null || true
    ip46tables -t mangle -I PREROUTING -i ${config.services.tailscale.interfaceName} -p tcp --dport 11434 -j DROP
  '';
  networking.firewall.extraStopCommands = ''
    iptables -D nixos-fw -p tcp -s 192.168.88.2 --dport 11434 -j nixos-fw-accept || true
    ip46tables -t mangle -D PREROUTING -i ${config.services.tailscale.interfaceName} -p tcp --dport 11434 -j DROP 2>/dev/null || true
  '';
  # nftables firewall (if networking.nftables.enable = true):
  # networking.firewall.extraInputRules = ''
  #   ip saddr 192.168.88.2 tcp dport 11434 accept
  # '';

  # Reach the LAN directly, even while Tailscale is on. The Pi advertises its own LAN
  # address, and Tailscale's rules (5210 to 5270) come before the main table, so
  # replies to the Pi would leave through Tailscale and get lost.
  networking.localCommands = ''
    ip rule del to 192.168.88.0/24 priority 5200 lookup main 2>/dev/null || true
    ip rule add to 192.168.88.0/24 priority 5200 lookup main
  '';

  custom.games.enable = true;
  # The YubiKey that stays plugged into the desktop first, then the keychain and backup keys
  custom.ssh.identityFiles = [
    "~/.ssh/id_yubi_desktop"
    "~/.ssh/id_yubi_daily"
    "~/.ssh/id_yubi_backup"
  ];
  # Transmission only goes out through Proton VPN (see docs/desktop.md)
  custom.transmission.vpn.enable = true;

  programs.kdeconnect.enable = false;

  networking = {
    firewall.allowedUDPPorts = [ 5678 ];
    interfaces.enp2s0.wakeOnLan.enable = true;
  };
}
