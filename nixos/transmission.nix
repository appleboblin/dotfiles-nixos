{
  config,
  pkgs,
  lib,
  inputs,
  user,
  ...
}:
let
  transmissionEnabled = config.services.transmission.enable or false;
  vpn = config.custom.transmission.vpn;
  vpnEnabled = transmissionEnabled && vpn.enable;

  # VPN-Confinement names: the namespace is "proton", its WireGuard interface "proton0"
  netns = "proton";
  wgInterface = "${netns}0";
  # VPN-Confinement defaults: Transmission's address in the namespace, and the host's end of the bridge
  namespaceAddress = "192.168.15.1";
  bridgeAddress = "192.168.15.5";
  rpcPort = 9091;
  # Proton's gateway inside the tunnel, which answers NAT-PMP
  protonGateway = "10.2.0.1";

  # Asks Proton for a forwarded port every 45 seconds (a mapping lasts 60), opens it in the
  # namespace firewall, and makes it Transmission's peer port. Runs inside the namespace.
  natpmp = pkgs.writeShellApplication {
    name = "proton-natpmp";
    runtimeInputs = [
      pkgs.libnatpmp
      pkgs.iptables
      pkgs.gnused
      config.services.transmission.package
    ];
    text = ''
      current=""

      open_port() {
        for proto in tcp udp; do
          iptables -C INPUT -i ${wgInterface} -p "$proto" --dport "$1" -j ACCEPT 2>/dev/null \
            || iptables -I INPUT -i ${wgInterface} -p "$proto" --dport "$1" -j ACCEPT
        done
      }

      close_port() {
        for proto in tcp udp; do
          iptables -D INPUT -i ${wgInterface} -p "$proto" --dport "$1" -j ACCEPT 2>/dev/null || true
        done
      }

      trap '[ -n "$current" ] && close_port "$current"' EXIT

      while true; do
        if udp=$(natpmpc -a 1 0 udp 60 -g ${protonGateway}) \
          && natpmpc -a 1 0 tcp 60 -g ${protonGateway} >/dev/null; then
          port=$(sed -n 's/^Mapped public port \([0-9]*\) protocol UDP.*/\1/p' <<<"$udp")
          if [ -n "$port" ] && [ "$port" != "$current" ]; then
            open_port "$port"
            if transmission-remote ${namespaceAddress}:${toString rpcPort} --port "$port" >/dev/null; then
              echo "Forwarded port is now $port"
              [ -n "$current" ] && close_port "$current"
              current="$port"
            else
              # Transmission isn't answering yet; try again next round
              close_port "$port"
            fi
          fi
        else
          echo "NAT-PMP request failed; is the WireGuard config for a P2P server with NAT-PMP on?" >&2
        fi
        sleep 45
      done
    '';
  };
in
{
  imports = [ inputs.vpn-confinement.nixosModules.default ];

  options.custom.transmission.vpn = {
    enable = lib.mkEnableOption "running Transmission only through Proton VPN, with a kill switch and port forwarding";
    wireguardConfigFile = lib.mkOption {
      type = lib.types.str;
      default = "/etc/wireguard/proton-transmission.conf";
      description = "Proton WireGuard config, kept out of the Nix store. Make it with NAT-PMP on, for a P2P server.";
    };
  };

  config = lib.mkMerge [
    {
      services.transmission = {
        enable = lib.mkDefault false;
        package = pkgs.transmission_4;
        # Group-writable, so the user (in the transmission group) can move and delete downloads
        downloadDirPermissions = "770";
        settings = {
          download-dir = "${config.services.transmission.home}/Downloads";
          umask = 2; # 002 in octal
        };
      };

      # transmission-setup applies downloadDirPermissions, but nixpkgs only orders it before
      # transmission and never starts it, so Downloads kept its old 750 mode. Pull it in.
      systemd.services.transmission = lib.mkIf transmissionEnabled {
        requires = [ "transmission-setup.service" ];
        after = [ "transmission-setup.service" ];
      };

      users.users.${user}.extraGroups = lib.mkIf transmissionEnabled [ "transmission" ];

      hm = lib.mkIf transmissionEnabled {
        # With the VPN, the daemon lives in its own namespace, so use a remote app instead of
        # transmission-gtk, which would run its own torrents outside the VPN.
        home.packages = [ (if vpnEnabled then pkgs.tremotesf else pkgs.transmission_4-gtk) ];
        xdg.mimeApps.defaultApplications."x-scheme-handler/magnet" =
          if vpnEnabled then "org.equeim.Tremotesf.desktop" else "transmission-gtk.desktop";
      };
    }

    (lib.mkIf vpnEnabled {
      # A network namespace whose only way out is the WireGuard tunnel: if the tunnel is down,
      # nothing inside it reaches the internet.
      vpnNamespaces.${netns} = {
        enable = true;
        inherit (vpn) wireguardConfigFile;
        inherit namespaceAddress bridgeAddress;
        # Lets the web UI and Tremotesf reach the daemon at 192.168.15.1:9091
        portMappings = [ rpcPort ];
      };

      systemd.services.transmission.vpnConfinement = {
        enable = true;
        vpnNamespace = netns;
      };

      services.transmission.settings = {
        rpc-bind-address = namespaceAddress;
        rpc-port = rpcPort;
        rpc-whitelist-enabled = true;
        # The host (through the bridge), and the port-forwarding service inside the namespace
        rpc-whitelist = "127.0.0.1,${namespaceAddress},${bridgeAddress}";
        # proton-natpmp sets the peer port; Transmission's own UPnP/NAT-PMP can't see Proton's gateway
        port-forwarding-enabled = false;
        peer-port-random-on-start = false;
      };

      systemd.services.proton-natpmp = {
        description = "Proton VPN port forwarding for Transmission";
        wantedBy = [ "transmission.service" ];
        partOf = [ "transmission.service" ];
        after = [ "transmission.service" ];
        vpnConfinement = {
          enable = true;
          vpnNamespace = netns;
        };
        serviceConfig = {
          ExecStart = lib.getExe natpmp;
          Restart = "always";
          RestartSec = 10;
        };
      };
    })
  ];
}
