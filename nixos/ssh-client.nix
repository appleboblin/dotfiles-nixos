# SSH client: the home network's hosts and their host keys, shared by every host.
# Each machine tries its YubiKey keys in order (custom.ssh.identityFiles).
# The key handle files aren't in this repo: get them with `ssh-keygen -K`.
{
  config,
  lib,
  ...
}:
let
  cfg = config.custom.ssh;

  # Settings every home host gets
  home =
    attrs:
    {
      identityFile = cfg.identityFiles;
      identitiesOnly = true;
    }
    // attrs;
in
{
  options.custom.ssh.identityFiles = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [
      "~/.ssh/id_yubi_daily"
      "~/.ssh/id_yubi_backup"
    ];
    description = ''
      The SSH keys this machine tries, in order, for the home hosts and
      GitHub. A YubiKey that isn't plugged in fails with "device not found"
      and SSH moves on to the next key. The default is the keychain key, then
      the backup key; the desktop puts its own YubiKey first.
    '';
  };

  config = {
    # Host keys, so a new machine doesn't have to trust them on first use.
    # Taken from the desktop's known_hosts on 2026-12-30.
    programs.ssh.knownHosts = {
      router = {
        hostNames = [
          "router"
          "router.lan"
          "192.168.88.1"
        ];
        publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAj6/hBbeYianLvPkyKA9eO+yXBXPiic34ucaONaEXlo";
      };
      pi5 = {
        hostNames = [
          "pi5"
          "192.168.88.2"
        ];
        publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIScK8fnw4N2xWC6dnLfNKBmMkslIvmeYnW971ggbYLp";
      };
      desktop = {
        hostNames = [
          "desktop"
          "192.168.88.3"
        ];
        publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIG0ndFZ9rN9BxMpK1pxlYICllPJBjXGsm9F2r3q/oHS2";
      };
      blocker = {
        hostNames = [
          "blocker"
          "192.168.2.10"
          "100.88.250.74"
        ];
        publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIB1wSmtmnfeBrGzuQciUEmNZP5U7anXXC7deH04GDTAA";
      };
      truenas = {
        hostNames = [
          "truenas"
          "192.168.2.16"
        ];
        publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOGhzsxLGqX5YG5RDdk9ZO3a85rjEc4OObBZ2PvRNnBw";
      };
      "github.com" = {
        hostNames = [ "github.com" ];
        publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl";
      };
    };

    hm.programs.ssh = {
      enable = true;
      enableDefaultConfig = false;

      matchBlocks = {
        pi5 = home {
          host = "pi5 192.168.88.2";
          hostname = "192.168.88.2";
          user = "appleboblin";
        };
        router = home {
          host = "router router.lan 192.168.88.1";
          hostname = "192.168.88.1";
          user = "appleboblin";
        };
        # The router through the Pi, from outside the LAN
        router-remote = home {
          hostname = "192.168.88.1";
          user = "appleboblin";
          proxyJump = "pi5";
        };
        desktop = home {
          host = "desktop 192.168.88.3";
          hostname = "192.168.88.3";
          user = "appleboblin";
        };
        blocker = home {
          host = "blocker 192.168.2.10 100.88.250.74";
          hostname = "192.168.2.10";
          user = "pi";
        };
        truenas = home {
          host = "truenas 192.168.2.16";
          hostname = "192.168.2.16";
          user = "admin";
        };
        "github.com" = home {
          user = "git";
        };
      };
    };
  };
}
