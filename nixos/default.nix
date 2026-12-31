{
  config,
  inputs,
  pkgs,
  lib,
  host,
  user,
  ...
}:
{
  imports = [
    ./boot.nix
    ./disk-alerts.nix
    ./fonts.nix
    ./games.nix
    ./localsend.nix
    ./noctalia.nix
    ./ssh-client.nix
    ./tailscale.nix
    ./transmission.nix
    ./virtualisation.nix
    ./zfs.nix
  ];

  # Nix Package Manager
  nix = {
    optimise.automatic = true;
    registry.dots.flake = inputs.self;
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      extra-substituters = [
        "https://catppuccin.cachix.org"
        "https://sonora.cachix.org"
      ];
      extra-trusted-public-keys = [
        "catppuccin.cachix.org-1:noG/4HkbhJb+lUAdKrph6LaozJvAeEEZj4N732IysmU="
        "sonora.cachix.org-1:qbPeDsvZPbwUWHpQS5Oe0bjz5oHAVscHem+MCzwrc9Q="
      ];
    };
  };

  i18n = {
    glibcLocales = pkgs.glibcLocales;
    # Select internationalisation properties.
    defaultLocale = "en_US.UTF-8";

    extraLocaleSettings = {
      LC_ADDRESS = "zh_TW.UTF-8";
      LC_IDENTIFICATION = "zh_TW.UTF-8";
      LC_MEASUREMENT = "zh_TW.UTF-8";
      LC_MONETARY = "zh_TW.UTF-8";
      LC_NAME = "en_US.UTF-8";
      LC_NUMERIC = "zh_TW.UTF-8";
      LC_PAPER = "zh_TW.UTF-8";
      LC_TELEPHONE = "en_US.UTF-8";
      LC_TIME = "en_GB.UTF-8";
    };

    # # Get fcitx5 working
    inputMethod = {
      enable = true;
      type = "fcitx5";

      fcitx5 = {
        waylandFrontend = true;
        addons = with pkgs; [
          fcitx5-gtk
          fcitx5-chewing
        ];
      };
    };
  };

  catppuccin.autoEnable = true;
  # Set your time zone.
  time.timeZone = "America/Los_Angeles";
  services = {
    accounts-daemon.enable = true;
    # https://discourse.nixos.org/t/timezones-how-to-setup-on-a-laptop/33853/8
    automatic-timezoned.enable = false; # uses country IP so vpn to other country will change time
    geoclue2.geoProviderUrl = "https://api.beacondb.net/v1/geolocate";

    # Enable CUPS to print documents.
    printing.enable = true;

    gnome.gnome-keyring.enable = true;

    pipewire = {
      enable = true;
      alsa.enable = true;
      alsa.support32Bit = true;
      pulse.enable = true;
    };

    speechd.enable = lib.mkOverride 999 false;

    # Power handeling
    power-profiles-daemon.enable = true;
    upower.enable = true;

    # security key
    yubikey-agent.enable = true;

    # iOS over USB
    usbmuxd = {
      enable = true;
      package = pkgs.usbmuxd2;
    };
    # services.gvfs.enable = true; # Mount, trash, and other functionalities
    gvfs = {
      enable = true;
      package = lib.mkForce pkgs.gnome.gvfs;
    };
    tumbler.enable = true; # Thumbnail support for images

    # List services that you want to enable:
    # allow /bin and /usr/bin shebangs to work
    envfs.enable = true;
    udev.packages = [
      pkgs.yubikey-personalization
      # TAG+="uaccess" only works in rules sorted before 73-seat-late.rules;
      # services.udev.extraRules lands in 99-local.rules, which is too late.
      (pkgs.writeTextFile {
        name = "uaccess-udev-rules";
        destination = "/etc/udev/rules.d/70-uaccess.rules";
        text = ''
          # Pixel 8
          SUBSYSTEM=="usb", ATTR{idVendor}=="18d1", ATTR{idProduct}=="4ee0|4ee2|4ee7|4eec", TAG+="uaccess", SYMLINK+="android%n"
          # CH341A USB SPI
          SUBSYSTEM=="usb", ATTR{idVendor}=="1a86", ATTR{idProduct}=="5512", TAG+="uaccess", SYMLINK+="ch341a_spi"
          # NXP LPC55 ROM bootloader (unmodified)
          SUBSYSTEM=="hidraw", ATTRS{idVendor}=="1fc9", ATTRS{idProduct}=="0021", TAG+="uaccess"
          # NXP LPC55 ROM bootloader (with Solo 2 VID:PID)
          SUBSYSTEM=="hidraw", ATTRS{idVendor}=="1209", ATTRS{idProduct}=="b000", TAG+="uaccess"
          # Solo 2
          SUBSYSTEM=="tty", ATTRS{idVendor}=="1209", ATTRS{idProduct}=="beee", TAG+="uaccess"
          SUBSYSTEM=="usb", ATTRS{idVendor}=="1209", ATTRS{idProduct}=="beee", TAG+="uaccess"
        '';
      })
    ];

    # Enable the OpenSSH daemon. Reachable over Tailscale by default (see networking.firewall); hosts can open more.
    openssh = {
      enable = true;
      openFirewall = lib.mkDefault false;
      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PermitRootLogin = "no";
      };
    };

    resolved = {
      enable = true;
      # Any machine on the network can answer LLMNR lookups with a fake address
      settings.Resolve.LLMNR = false;
    };

    # fstrim
    fstrim = {
      enable = true;
      interval = "weekly";
    };
  };

  security = {
    rtkit.enable = true;
    polkit.enable = true;
    pam = {
      u2f.enable = true;
      services = {
        login = {
          enableGnomeKeyring = true;
          u2f.enable = false;
        };
        greetd = {
          enableGnomeKeyring = true;
          u2f.enable = false;
        };
      };
    };
  };

  xdg.portal = {
    enable = true;
    extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
  };

  hardware = {
    flipperzero.enable = true;
    # OpenGL
    graphics = {
      enable = true;
      enable32Bit = true;
    };
  };

  zramSwap = {
    enable = true;
    algorithm = "zstd";
  };

  # Define a user account. Don't forget to set a password with ‘passwd’.
  users.users.${user} = {
    isNormalUser = true;
    description = "${user}";
    initialPassword = "password";
    extraGroups = [
      "networkmanager"
      "wheel"
      "dialout"
    ];
    openssh.authorizedKeys.keyFiles = [
      ./keys/id_ed25519.pub
      ./keys/id_yubi_desktop.pub
      ./keys/id_yubi_daily.pub
      ./keys/id_yubi_backup.pub
    ];
  };

  documentation.doc.enable = false;

  nixpkgs.config = {
    allowUnfree = true;
    # Radicle is marked insecure because traffic between nodes isn't encrypted,
    # so private repos aren't private. Fine for public repos (home-manager/programs/radicle.nix).
    allowInsecurePredicate = pkg: lib.getName pkg == "radicle-node";
  };

  environment = {
    sessionVariables = {
      EDITOR = "zeditor -w";
      ELECTRON_OZONE_PLATFORM_HINT = "auto";
      NIXOS_OZONE_WL = "1";
      QT_QPA_PLATFORM = "wayland;xcb";
      QT_WAYLAND_DISABLE_WINDOWDECORATION = "1";
      SDL_VIDEODRIVER = "wayland,x11";
      _JAVA_AWT_WM_NONREPARENTING = "1";
      TERMINAL = "footclient";
      XMODIFIERS = "@im=fcitx";
    };

    systemPackages = with pkgs; [
      killall
      wget
      usbutils
      git
      git-lfs
      nvtopPackages.full
      fzf
      nfs-utils # nfs file share
      cifs-utils
      libimobiledevice
      libheif
      ffmpeg
      imagemagick
      zip
      rar
      unzip
      p7zip
      rsync
      ntfs3g
      yubioath-flutter
      solo2-cli
      tree
    ];
  };

  programs = {
    nix-ld.enable = true;
    flashrom.enable = true;
    dconf.enable = true;
    yubikey-touch-detector.enable = true;

    nh = {
      enable = true;
      flake = "/home/${user}/dotfiles-nixos";
      clean = {
        enable = true;
        extraArgs = "--keep-since 14d --keep 5";
      };
    };
  };
  systemd.services = lib.mapAttrs' (
    name: _: lib.nameValuePair "home-manager-${name}" { environment.GIO_USE_VFS = "local"; }
  ) config.home-manager.users;
  networking = {
    # Enable networking
    networkmanager.enable = true;

    hostName = host;

    firewall = {
      enable = true;
      # if packets are still dropped, they will show up in dmesg
      logReversePathDrops = true;
      # ssh
      interfaces.${config.services.tailscale.interfaceName}.allowedTCPPorts = [ 22 ];
      extraCommands = ''
        iptables -t raw -A OUTPUT -p udp -m udp --dport 137 -j CT --helper netbios-ns
      '';
    };
  };

  # Don't Delete
  system.stateVersion = "23.11";
}
